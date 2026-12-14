import SwiftUI

/// The creature, alive: breathing, idle behaviours, mood, elemental particles, tap + pet
/// reactions with speech bubbles. Everything is computed from the clock (TimelineView), so it
/// stays smooth and costs nothing when off screen. Respects Reduce Motion.
struct LivingCreatureView: View {
    var sprite: String
    var lineID: String
    var lineColor: Color
    var mood: CreatureMood
    var size: CGFloat = 170
    /// A line to say as soon as it changes (e.g. from a rule).
    var externalLine: String? = nil
    /// Called when Nines pets it (long press). Used for Bond XP.
    var onPet: (() -> Void)? = nil
    /// Called with every line she says (Home uses it to speak them in Nyx's voice).
    var onSay: ((String) -> Void)? = nil

    @State private var start = Date()
    @State private var behaviour: Behaviour = .none
    @State private var behaviourStart = Date.distantPast
    @State private var facingLeft = false
    @State private var bubble: String?
    @State private var bubbleStart = Date.distantPast
    @State private var tapStart = Date.distantPast
    @State private var petStart = Date.distantPast
    @State private var tapCount = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Behaviour: CaseIterable { case none, hop, doubleHop, wiggle, look, flop, stretch }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSince(start)
            let pose = pose(at: context.date, t: t)
            ZStack(alignment: .bottom) {
                aura(t: t)
                shadow(lift: pose.lift)
                ParticleField(lineID: lineID, mood: mood, color: lineColor, time: t, size: size,
                              burst: context.date.timeIntervalSince(tapStart),
                              hearts: context.date.timeIntervalSince(petStart),
                              enabled: !reduceMotion)
                AnySpriteView(sprite: sprite, lineColor: lineColor, size: size)
                    .scaleEffect(x: pose.scaleX * (facingLeft ? -1 : 1), y: pose.scaleY, anchor: .bottom)
                    .rotationEffect(.degrees(pose.rotation), anchor: .bottom)
                    .offset(x: pose.x, y: -pose.lift)
                if let bubble, context.date.timeIntervalSince(bubbleStart) < 3.2 {
                    SpeechBubble(text: bubble)
                        .offset(y: -size * 0.98)
                        .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                }
            }
            .frame(width: size * 1.6, height: size * 1.25, alignment: .bottom)
        }
        .contentShape(Rectangle())
        .onTapGesture { tapped() }
        .onLongPressGesture(minimumDuration: 0.45) { petted() }
        .task(id: mood) { await idleLoop() }
        .onChange(of: externalLine) { _, line in if let line { say(line) } }
        .accessibilityElement()
        .accessibilityLabel(lineID == "nyx" ? "Nyx" : "Your hero. \(mood.line)")
        .accessibilityHint("Tap to poke it, press and hold to pet it.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Pet") { petted() }
    }

    // MARK: Pose

    struct Pose { var lift: CGFloat = 0; var scaleX: CGFloat = 1; var scaleY: CGFloat = 1; var rotation: Double = 0; var x: CGFloat = 0 }

    private func pose(at date: Date, t: TimeInterval) -> Pose {
        var p = Pose()
        guard !reduceMotion else { return p }
        let speed: Double = mood == .sleepy ? 0.55 : (mood == .hyped ? 1.6 : 1)
        // Breathing: squash and stretch from the feet.
        let breath = sin(t * 2 * .pi / 2.4 * speed)
        p.scaleY = 1 + 0.035 * breath
        p.scaleX = 1 - 0.02 * breath

        // Tap reaction: a big jump with squash on take-off and landing.
        let tapT = date.timeIntervalSince(tapStart)
        if tapT >= 0 && tapT < 0.75 {
            p.lift += jump(tapT, duration: 0.75, height: size * 0.32)
            p.rotation += tapCount % 3 == 2 ? 360 * min(1, tapT / 0.6) : 0
            applySquash(&p, tapT, duration: 0.75)
        }

        // Idle behaviours.
        let bT = date.timeIntervalSince(behaviourStart)
        switch behaviour {
        case .hop where bT < 0.5:
            p.lift += jump(bT, duration: 0.5, height: size * 0.12)
            applySquash(&p, bT, duration: 0.5)
        case .doubleHop where bT < 1.0:
            let local = bT.truncatingRemainder(dividingBy: 0.5)
            p.lift += jump(local, duration: 0.5, height: size * 0.14)
            applySquash(&p, local, duration: 0.5)
        case .wiggle where bT < 0.9:
            p.rotation += 7 * sin(bT * 2 * .pi * 3.3) * (1 - bT / 0.9)
        case .look where bT < 1.6:
            p.x += size * 0.05 * sin(bT / 1.6 * .pi)
        case .flop where bT < 3.0:
            // "dramatically flops over" — lazy mood only
            let k = bT < 0.4 ? bT / 0.4 : (bT > 2.5 ? (3.0 - bT) / 0.5 : 1)
            p.rotation += -78 * k
            p.x += -size * 0.12 * k
        case .stretch where bT < 1.2:
            let k = sin(bT / 1.2 * .pi)
            p.scaleY += 0.12 * k
            p.scaleX -= 0.06 * k
        default:
            break
        }
        // Petting: happy shimmy.
        let petT = date.timeIntervalSince(petStart)
        if petT >= 0 && petT < 1.2 {
            p.rotation += 5 * sin(petT * 2 * .pi * 2.5)
            p.scaleY += 0.04 * sin(petT * .pi / 1.2)
        }
        return p
    }

    private func jump(_ t: TimeInterval, duration: TimeInterval, height: CGFloat) -> CGFloat {
        let u = t / duration
        return height * CGFloat(max(0, 4 * u * (1 - u)))
    }

    private func applySquash(_ p: inout Pose, _ t: TimeInterval, duration: TimeInterval) {
        let u = t / duration
        if u < 0.12 || u > 0.88 {
            let k = u < 0.12 ? (0.12 - u) / 0.12 : (u - 0.88) / 0.12
            p.scaleY -= 0.16 * k
            p.scaleX += 0.12 * k
        } else {
            p.scaleY += 0.08
            p.scaleX -= 0.05
        }
    }

    // MARK: Decor

    private func aura(t: TimeInterval) -> some View {
        Circle()
            .fill(RadialGradient(colors: [lineColor.opacity(0.42), lineColor.opacity(0.0)],
                                 center: .center, startRadius: 4, endRadius: size * 0.75))
            .frame(width: size * 1.5, height: size * 1.5)
            .scaleEffect(reduceMotion ? 1 : 1 + 0.05 * sin(t * 1.3))
            .offset(y: size * 0.05)
            .allowsHitTesting(false)
    }

    private func shadow(lift: CGFloat) -> some View {
        Ellipse()
            .fill(Theme.black.opacity(0.35))
            .frame(width: size * 0.55 * max(0.5, 1 - lift / size), height: size * 0.09)
            .offset(y: size * 0.02)
            .allowsHitTesting(false)
    }

    // MARK: Interaction

    private func tapped() {
        tapStart = Date()
        tapCount += 1
        say(CreatureQuips.tap(lineID: lineID, mood: mood, count: tapCount))
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        SoundFX.shared.play(.pop)
    }

    private func petted() {
        petStart = Date()
        say(CreatureQuips.pet(lineID: lineID))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        SoundFX.shared.play(.success)
        onPet?()
    }

    private func say(_ text: String) {
        onSay?(text)
        withAnimation(.spring(duration: 0.35, bounce: 0.4)) {
            bubble = text
            bubbleStart = Date()
        }
    }

    private func idleLoop() async {
        guard !reduceMotion else { return }
        // Say hi once when it appears.
        try? await Task.sleep(for: .seconds(1.2))
        if bubble == nil { say(CreatureQuips.greeting(mood: mood, lineID: lineID)) }
        while !Task.isCancelled {
            let wait: Double = switch mood {
            case .hyped: .random(in: 1.2...2.5)
            case .sleepy: .random(in: 6...10)
            default: .random(in: 3...6.5)
            }
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            let next: Behaviour
            switch mood {
            case .lazy: next = [.flop, .flop, .stretch, .wiggle].randomElement()!
            case .sleepy: next = [.stretch, .none, .none].randomElement()!
            case .hyped: next = [.doubleHop, .hop, .hop, .wiggle].randomElement()!
            default: next = [.hop, .wiggle, .look, .stretch, .doubleHop].randomElement()!
            }
            if next == .look { facingLeft.toggle() }
            behaviour = next
            behaviourStart = Date()
            if Int.random(in: 0..<5) == 0 { say(CreatureQuips.idle(lineID: lineID, mood: mood)) }
        }
    }
}

// MARK: - Particles

/// Pixel-square particles: gold runes (Mind), embers (Body), violet sparks (Spark),
/// Zzz when sleepy, a burst on tap, hearts when petted.
struct ParticleField: View {
    var lineID: String
    var mood: CreatureMood
    var color: Color
    var time: TimeInterval
    var size: CGFloat
    var burst: TimeInterval
    var hearts: TimeInterval
    var enabled: Bool

    var body: some View {
        Canvas { ctx, canvas in
            guard enabled else { return }
            let cx = canvas.width / 2, base = canvas.height
            let px = max(2, (size / 64).rounded())
            let (main, glow) = palette
            let count = mood == .sleepy ? 3 : (mood == .hyped ? 12 : 8)
            for i in 0..<count {
                let seed = Double(i) * 12.9898
                let period = 2.6 + (seed.truncatingRemainder(dividingBy: 1.7))
                let phase = (time / period + Double(i) / Double(count)).truncatingRemainder(dividingBy: 1)
                let x0 = cx + CGFloat(sin(seed) * 0.42) * size
                var x = x0, y = base - size * 0.15 - CGFloat(phase) * size * 0.95
                switch lineID {
                case "spark": x += CGFloat(sin(time * 9 + seed) * 3) * px   // jittery sparks
                case "body": x += CGFloat(sin(phase * 6 + seed) * 5)        // drifting embers
                default: x += CGFloat(sin(phase * 3 + seed) * 8)            // floating runes
                }
                let alpha = phase < 0.15 ? phase / 0.15 : (1 - phase)
                let s = px * (lineID == "mind" ? 2 : (i % 3 == 0 ? 2 : 1))
                let rect = CGRect(x: (x / px).rounded() * px, y: (y / px).rounded() * px, width: s, height: s)
                ctx.fill(Path(rect), with: .color((i % 2 == 0 ? main : glow).opacity(alpha * 0.9)))
                if lineID == "mind" {
                    // rune: a small plus shape
                    ctx.fill(Path(rect.insetBy(dx: -px, dy: 0).insetBy(dx: 0, dy: px * 0.5)), with: .color(glow.opacity(alpha * 0.5)))
                }
            }
            if mood == .sleepy { drawZzz(ctx, cx: cx, base: base, px: px) }
            if burst >= 0 && burst < 0.7 { drawBurst(ctx, cx: cx, base: base, px: px, t: burst, colors: [main, glow]) }
            if hearts >= 0 && hearts < 1.6 { drawHearts(ctx, cx: cx, base: base, px: px, t: hearts) }
        }
        .allowsHitTesting(false)
    }

    private var palette: (Color, Color) {
        switch lineID {
        case "body": (Color(hex: 0xFF7A3A), Color(hex: 0xFFC24A))
        case "spark": (Color(hex: 0x9B7FD6), Color(hex: 0xF6B3C4))
        default: (Color(hex: 0xFFC24A), Color(hex: 0xFFF1A8))
        }
    }

    private func drawZzz(_ ctx: GraphicsContext, cx: CGFloat, base: CGFloat, px: CGFloat) {
        // 3×3 pixel "Z"s drifting up and right.
        let z: [(Int, Int)] = [(0, 0), (1, 0), (2, 0), (1, 1), (0, 2), (1, 2), (2, 2)]
        for i in 0..<3 {
            let phase = (time / 3.2 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let ox = cx + size * 0.25 + CGFloat(phase) * size * 0.3
            let oy = base - size * 0.7 - CGFloat(phase) * size * 0.45
            let scale = px * (1 + CGFloat(phase))
            for (dx, dy) in z {
                ctx.fill(Path(CGRect(x: ox + CGFloat(dx) * scale, y: oy + CGFloat(dy) * scale, width: scale, height: scale)),
                         with: .color(Theme.lavender.opacity(1 - phase)))
            }
        }
    }

    private func drawBurst(_ ctx: GraphicsContext, cx: CGFloat, base: CGFloat, px: CGFloat, t: TimeInterval, colors: [Color]) {
        let u = CGFloat(t / 0.7)
        for i in 0..<14 {
            let angle = Double(i) / 14 * 2 * .pi
            let r = size * (0.25 + 0.5 * u)
            let x = cx + CGFloat(cos(angle)) * r
            let y = base - size * 0.45 + CGFloat(sin(angle)) * r * 0.8
            ctx.fill(Path(CGRect(x: x, y: y, width: px * 2, height: px * 2)), with: .color(colors[i % 2].opacity(Double(1 - u))))
        }
    }

    private func drawHearts(_ ctx: GraphicsContext, cx: CGFloat, base: CGFloat, px: CGFloat, t: TimeInterval) {
        let heart: [(Int, Int)] = [(1, 0), (3, 0), (0, 1), (1, 1), (2, 1), (3, 1), (4, 1), (1, 2), (2, 2), (3, 2), (2, 3)]
        for i in 0..<4 {
            let local = t - Double(i) * 0.18
            guard local > 0 else { continue }
            let u = CGFloat(min(1, local / 1.2))
            let ox = cx + CGFloat([-0.3, 0.25, -0.1, 0.35][i]) * size
            let oy = base - size * 0.6 - u * size * 0.5
            for (dx, dy) in heart {
                ctx.fill(Path(CGRect(x: ox + CGFloat(dx) * px, y: oy + CGFloat(dy) * px, width: px, height: px)),
                         with: .color(Theme.rose.opacity(Double(1 - u))))
            }
        }
    }
}

// MARK: - Speech bubble

struct SpeechBubble: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(Theme.black)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.cream))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.black, lineWidth: 2))
            .overlay(alignment: .bottom) {
                Triangle().fill(Theme.cream).frame(width: 12, height: 8)
                    .overlay(Triangle().stroke(Theme.black, lineWidth: 2))
                    .offset(y: 7)
            }
            .frame(maxWidth: 240)
            .fixedSize(horizontal: false, vertical: true)
            .allowsHitTesting(false)
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
    }
}

// MARK: - Lines

enum CreatureQuips {
    static func greeting(mood: CreatureMood, lineID: String = "") -> String {
        if lineID == "nyx" { return mood == .sleepy ? NyxLines.sleepy.randomElement()! : NyxLines.greetings.randomElement()! }
        return switch mood {
        case .sleepy: "…five more minutes."
        case .lazy: "Oh. You're back. I was resting. For days."
        case .studying: "Deadline soon. I'm watching it."
        case .hyped: "AGAIN! Tell me more!"
        default: ["Yo, Nines!", "Sup boss.", "Ready when you are.", "What we doing today?"].randomElement()!
        }
    }

    static func tap(lineID: String, mood: CreatureMood, count: Int) -> String {
        if lineID == "nyx" {
            if mood == .sleepy { return NyxLines.sleepy.randomElement()! }
            if mood == .hyped { return NyxLines.cheer.randomElement()! }
            return NyxLines.taps.randomElement()!
        }
        if count % 7 == 0 { return "Okay okay, I'm awake!! 😤" }
        if mood == .sleepy { return ["Zzz… huh?", "It's so late lah…", "Mm. Bed."].randomElement()! }
        let byLine: [String] = switch lineID {
        case "mind": ["Focus mode: ON.", "Got a deadline? Tell me.", "I read your notes. All of them.", "Plans are just quests with dates."]
        case "body": ["Walk later? Just 10 minutes.", "I'm warming up 🔥", "Showing up is the workout.", "Leg day? …no? okay."]
        case "hero": ["Main character energy.", "Quest log's looking juicy.", "Grind now, flex later.", "Side quest: drink water.", "XP doesn't farm itself lah.", "Hey! That's my hitbox."]
        default: ["Hum me a riff.", "Prank someone today. Harmlessly.", "*fuzz noises*", "Make something weird."]
        }
        return (byLine + ["Hey!", "Hehe.", "Poke back!"]).randomElement()!
    }

    static func pet(lineID: String) -> String {
        if lineID == "nyx" { return ["Haha you're always one step ahead of me.", "I'm glowing like a neon disco ball.", "❤️", "+1 Spirit, nice."].randomElement()! }
        return ["❤️", "Hehe, that tickles.", "Best human.", "+1 Spirit, nice."].randomElement()!
    }

    static func idle(lineID: String, mood: CreatureMood) -> String {
        if lineID == "nyx" { return mood == .sleepy ? NyxLines.sleepy.randomElement()! : NyxLines.idle.randomElement()! }
        return switch mood {
        case .lazy: ["*dramatic sigh*", "We should move. Eventually.", "So… a walk?"].randomElement()!
        case .studying: ["That deadline isn't gonna do itself.", "One small chunk now?"].randomElement()!
        default: ["…", "♪", "Thinking about snacks.", "What's due this week again?"].randomElement()!
        }
    }
}

/// Draws the pixel hero for a "hero:" appearance code, or a legacy creature sprite.
struct AnySpriteView: View {
    var sprite: String
    var lineColor: Color = Theme.accent
    var size: CGFloat

    var body: some View {
        if let look = HeroLook(code: sprite) {
            let raw = size / CGFloat(HeroSprite.height)
            HeroSpriteView(look: look, pixel: raw >= 1 ? floor(raw) : raw)
                .frame(width: size, height: size, alignment: .bottom)
        } else {
            CreatureSpriteView(sprite: sprite, lineColor: lineColor, size: size, animated: false)
        }
    }
}
