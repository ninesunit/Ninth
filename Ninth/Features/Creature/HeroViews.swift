import SwiftUI

// MARK: - Scene

/// Pixel backdrop behind the hero: sky follows the real time of day, stars at night,
/// a chunky grass strip for the ground.
struct HeroScene: View {
    var date = Date()

    var body: some View {
        let hour = HeroMath.calendar.component(.hour, from: date)
        let sky: (UInt32, UInt32) = switch hour {
        case 5..<7: (0xF6A05A, 0xF6B3C4)
        case 7..<17: (0x5F95E0, 0x9FD2F5)
        case 17..<19: (0x6D55B0, 0xF6A05A)
        default: (0x231A2E, 0x3C4B91)
        }
        let night = hour < 5 || hour >= 19
        Canvas { ctx, size in
            let rows = 12
            let h = size.height / CGFloat(rows)
            for i in 0..<rows {   // banded (dithered-looking) pixel sky
                let t = Double(i) / Double(rows - 1)
                ctx.fill(Path(CGRect(x: 0, y: CGFloat(i) * h, width: size.width, height: h + 1)), with: .color(mix(sky.0, sky.1, t)))
            }
            let px: CGFloat = 4
            if night {
                for i in 0..<18 {
                    let x = CGFloat((i * 97 + 31) % 360) / 360 * size.width
                    let y = CGFloat((i * 53 + 17) % 100) / 100 * size.height * 0.55
                    ctx.fill(Path(CGRect(x: floor(x / px) * px, y: floor(y / px) * px, width: px, height: px)), with: .color(.white.opacity(i % 3 == 0 ? 0.9 : 0.5)))
                }
                ctx.fill(Path(CGRect(x: size.width * 0.8, y: size.height * 0.12, width: px * 4, height: px * 4)), with: .color(Color(hex: 0xFFF1A8)))
            } else {
                ctx.fill(Path(CGRect(x: size.width * 0.78, y: size.height * 0.1, width: px * 5, height: px * 5)), with: .color(Color(hex: 0xFFD97D)))
                for (cx, cy) in [(CGFloat(0.12), CGFloat(0.2)), (CGFloat(0.45), CGFloat(0.1))] {   // two blocky clouds
                    let x = size.width * cx, y = size.height * cy
                    ctx.fill(Path(CGRect(x: x, y: y + px, width: px * 10, height: px * 2)), with: .color(.white.opacity(0.85)))
                    ctx.fill(Path(CGRect(x: x + px * 2, y: y, width: px * 5, height: px)), with: .color(.white.opacity(0.85)))
                }
            }
            // ground
            let groundY = size.height - 18
            ctx.fill(Path(CGRect(x: 0, y: groundY, width: size.width, height: 18)), with: .color(Color(hex: night ? 0x3F8A5C : 0x74C77F)))
            ctx.fill(Path(CGRect(x: 0, y: groundY + 8, width: size.width, height: 10)), with: .color(Color(hex: 0x5F3B2C)))
            var x: CGFloat = 0
            var k = 0
            while x < size.width {   // grass tufts
                if k % 3 == 0 { ctx.fill(Path(CGRect(x: x, y: groundY - px, width: px, height: px)), with: .color(Color(hex: 0x3F8A5C))) }
                x += px * 2; k += 1
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius - 2, style: .continuous))
    }

    private func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> Color {
        func c(_ v: UInt32, _ s: UInt32) -> Double { Double((v >> s) & 0xFF) / 255 }
        return Color(.sRGB, red: c(a, 16) + (c(b, 16) - c(a, 16)) * t,
                     green: c(a, 8) + (c(b, 8) - c(a, 8)) * t,
                     blue: c(a, 0) + (c(b, 0) - c(a, 0)) * t)
    }
}

// MARK: - Home card

struct HeroCard: View {
    @Environment(AppContainer.self) private var container
    @State private var showSheet = false
    @State private var showTalk = false

    var body: some View {
        let hero = container.creature
        let mood = hero.mood(hasDeadlineSoon: container.index.hasDeadlineSoon)
        VStack(spacing: 12) {
            LivingCreatureView(sprite: hero.spriteCode, lineID: "nyx", lineColor: Theme.purple, mood: mood, size: 120,
                               externalLine: container.rules.pendingLine, onPet: { hero.pet() },
                               onSay: { line in if container.voice.speakQuips { container.voice.speak(line) } })
            .frame(maxWidth: .infinity)
            .padding(.top, 30)
            .background(HeroScene())
            .overlay(alignment: .bottomTrailing) {
                Button { showTalk = true; SoundFX.shared.play(.open) } label: {
                    Label("Talk", systemImage: "mic.fill").font(.caption.weight(.heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill(Theme.purple))
                        .overlay(Capsule().strokeBorder(Theme.black, lineWidth: 2))
                }
                .padding(8)
                .padding(.bottom, 14)
                .accessibilityLabel("Talk to Nyx")
            }
            .overlay(alignment: .topLeading) {
                Text("NYX").font(.caption.weight(.black)).tracking(2).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Rectangle().fill(Theme.purple))
                    .overlay(Rectangle().strokeBorder(Theme.black, lineWidth: 2))
                    .padding(8)
            }

            Button { showSheet = true } label: {
                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(hero.displayName).font(.title2.weight(.heavy))
                        Text("LV \(hero.level)").font(.headline.monospacedDigit().weight(.heavy)).foregroundStyle(Theme.gold)
                        Spacer()
                        Text(hero.title.uppercased()).font(.caption2.weight(.heavy)).tracking(1).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    }
                    PixelProgressBar(value: hero.levelProgress, color: Theme.gold)
                    HStack(spacing: 8) {
                        ForEach(CreatureStat.allCases, id: \.self) { stat in
                            SkillChip(stat: stat, level: hero.skillLevel(stat))
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(hero.displayName), level \(hero.level) \(hero.title). Open hero sheet.")
        }
        .card(tint: Theme.gold)
        .sheet(isPresented: $showSheet) { NavigationStack { HeroSheet() } }
        .sheet(isPresented: $showTalk) { TalkToNyxView().presentationDetents([.large]) }
    }
}

struct SkillChip: View {
    var stat: CreatureStat
    var level: Int

    var body: some View {
        VStack(spacing: 2) {
            Text("\(level)").font(.headline.monospacedDigit())
            Text(stat.label.uppercased()).font(.system(size: 9, weight: .heavy)).tracking(0.5)
                .foregroundStyle(Theme.color(for: stat))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.color(for: stat).opacity(0.15)))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.color(for: stat).opacity(0.6), lineWidth: 1.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stat.label) level \(level)")
    }
}

// MARK: - Quests

struct QuestsCard: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        let quests = container.creature.quests
        if !quests.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Quests", systemImage: "scroll.fill").font(.headline)
                    Spacer()
                    Text("auto-tracked").font(.caption2.weight(.heavy)).tracking(0.5).foregroundStyle(.secondary)
                }
                ForEach(quests) { q in QuestRow(quest: q) }
            }
            .card()
        }
    }
}

struct QuestRow: View {
    var quest: HeroMath.Quest

    var body: some View {
        let color = Theme.color(for: quest.stat)
        HStack(spacing: 10) {
            Image(systemName: quest.done ? "checkmark.seal.fill" : quest.symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(quest.done ? Theme.green : color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(quest.title).font(.subheadline.weight(.semibold)).strikethrough(quest.done)
                    if quest.isWeekly {
                        Text("WEEKLY").font(.system(size: 8, weight: .heavy)).padding(.horizontal, 4).padding(.vertical, 1)
                            .background(Capsule().fill(Theme.purple.opacity(0.25)))
                    }
                    Spacer()
                    Text("+\(quest.reward) XP").font(.caption.monospacedDigit().weight(.heavy)).foregroundStyle(quest.done ? Theme.green : Theme.gold)
                }
                Text(quest.detail).font(.caption).foregroundStyle(.secondary)
                PixelProgressBar(value: quest.fraction, color: quest.done ? Theme.green : color, segments: 12)
                    .frame(height: 10)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(quest.title). \(quest.detail). \(Int(quest.fraction * 100)) percent. \(quest.done ? "Done." : "")")
    }
}

// MARK: - Hero sheet: skills, achievements, wardrobe

struct HeroSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var editingLook = false

    var body: some View {
        let hero = container.creature
        ScrollView {
            VStack(spacing: 16) {
                HeroSpriteView(look: hero.look, pixel: 6)
                    .padding(.top, 12)
                    .frame(maxWidth: .infinity)
                    .background(HeroScene())
                    .card()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Level \(hero.level) · \(hero.title)").font(.headline)
                    PixelProgressBar(value: hero.levelProgress, color: Theme.gold)
                    Text("\(HeroMath.xpToReach(level: hero.level + 1) - hero.totalXP) XP to level \(hero.level + 1)")
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(CreatureStat.allCases, id: \.self) { stat in
                        let xp = hero.state?.xp(stat) ?? 0
                        HStack {
                            Text(stat.label).font(.subheadline.weight(.semibold)).frame(width: 64, alignment: .leading)
                            PixelProgressBar(value: HeroMath.progress(forXP: xp * 4 / 3), color: Theme.color(for: stat), segments: 14)
                            Text("Lv \(hero.skillLevel(stat))").font(.caption.monospacedDigit()).frame(width: 40, alignment: .trailing)
                        }
                    }
                    Text("Study = classes, deadlines, focus. Fitness = gym, runs, steps. Craft = music, ideas, food spots. Spirit = talking to Nyx + quests.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .card()

                VStack(alignment: .leading, spacing: 10) {
                    Label("Achievements", systemImage: "trophy.fill").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                        ForEach(hero.achievements) { a in
                            VStack(spacing: 4) {
                                Image(systemName: a.unlocked ? a.symbol : "lock.fill")
                                    .font(.title2)
                                    .foregroundStyle(a.unlocked ? Theme.gold : Theme.stone)
                                Text(a.title).font(.caption.weight(.bold)).multilineTextAlignment(.center)
                                Text(a.detail).font(.system(size: 10)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity, minHeight: 92)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 8).fill(a.unlocked ? Theme.gold.opacity(0.15) : Theme.stone.opacity(0.1)))
                            .opacity(a.unlocked ? 1 : 0.7)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 10) {
                    Label("Gear", systemImage: "backpack.fill").font(.headline)
                    Text("New accessories for Nyx unlock as your skills level up. Tap to put them on her.").font(.caption).foregroundStyle(.secondary)
                    let unlocked = hero.unlockedGear
                    ForEach(HeroMath.gear) { g in
                        let has = unlocked.contains(g.id)
                        let on = hero.look.gear.contains(g.id)
                        Button {
                            guard has else { return }
                            var look = hero.look
                            if on { look.gear.removeAll { $0 == g.id } } else { look.gear.append(g.id) }
                            hero.look = look
                            SoundFX.shared.play(.select)
                        } label: {
                            HStack {
                                Image(systemName: has ? (on ? "checkmark.circle.fill" : "circle") : "lock.fill")
                                    .foregroundStyle(has ? Theme.green : Theme.stone)
                                Text(g.name).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(g.stat.map { "\($0.label) \(g.level)" } ?? "Level \(g.level)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(!has)
                    }
                    Button("Customize Nyx") { editingLook = true }
                        .buttonStyle(PixelButtonStyle(fill: Theme.sky, foreground: Theme.black))
                }
                .card()
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("You & Nyx")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .sheet(isPresented: $editingLook) { HeroCreatorView(isEditing: true) }
        .task { await hero.refreshQuests() }
    }
}

// MARK: - Creator

/// First launch (and "Change look"): make your pixel self. Name defaults to Nines.
struct HeroCreatorView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    var isEditing = false
    @State private var name = ""
    @State private var look = HeroLook()
    @State private var loaded = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(isEditing ? "Customize Nyx" : "Meet Nyx")
                    .font(.largeTitle.bold())
                    .padding(.top, 20)
                if !isEditing {
                    Text("Nyx is your own AI assistant — she lives on your phone, runs offline, and keeps your whole life organised. Make her look how you like; you can change it any time. Everything you do still levels **you** up.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                HeroSpriteView(look: look, pixel: 7)
                    .padding(.top, 16)
                    .frame(maxWidth: .infinity)
                    .background(HeroScene())
                    .card()
                    .animation(.snappy, value: look)

                VStack(alignment: .leading, spacing: 6) {
                    Text("What should Nyx call you?").font(.subheadline.weight(.semibold))
                    TextField("Your name", text: $name)
                        .textInputAutocapitalization(.words)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.cardBackground))
                        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
                }

                chips("Hair", options: HeroLook.hairStyles, selected: look.hair) { look.hair = $0 }
                picker("Hair colour", count: HeroSprite.hairColors.count, selected: look.hairColor, color: { HeroSprite.hairColors[$0].0 }) { look.hairColor = $0 }
                chips("Outfit", options: HeroLook.tops, selected: look.top) { look.top = $0 }
                picker("Outfit colour", count: HeroSprite.outfits.count, selected: look.outfit, color: { HeroSprite.outfits[$0].0 }) { look.outfit = $0 }
                picker("Skin", count: HeroSprite.skins.count, selected: look.skin, color: { HeroSprite.skins[$0].0 }) { look.skin = $0 }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Accessories").font(.subheadline.weight(.semibold))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                        ForEach(HeroLook.freeGear + HeroMath.gear.filter { container.creature.unlockedGear.contains($0.id) }.map(\.id), id: \.self) { g in
                            let on = look.gear.contains(g)
                            Button {
                                if on { look.gear.removeAll { $0 == g } } else { look.gear.append(g) }
                                SoundFX.shared.play(.select)
                            } label: {
                                Text(g == "star" ? "Star clip" : g.capitalized)
                                    .font(.caption.weight(.bold))
                                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(on ? Theme.purple : Theme.purple.opacity(0.15)))
                                    .foregroundStyle(on ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(isEditing ? "Save" : "Say hi to Nyx") {
                    SoundFX.shared.play(.levelUp)
                    if isEditing {
                        container.creature.look = look
                        container.creature.rename(name)
                        dismiss()
                    } else {
                        container.creature.startHero(name: name.isEmpty ? "Nines" : name, look: look)
                    }
                }
                .buttonStyle(PixelButtonStyle(fill: Theme.gold, foreground: Theme.black))
                .padding(.bottom, 24)
            }
            .padding()
        }
        .background(Theme.background)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            look = container.creature.look
            name = container.creature.state?.nickname ?? "Nines"
        }
    }

    private func chips(_ title: String, options: [String], selected: String, set: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                ForEach(options, id: \.self) { o in
                    Button { set(o); SoundFX.shared.play(.select) } label: {
                        Text(o == "spacebuns" ? "Space buns" : (o == "twintails" ? "Twin tails" : o.capitalized))
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 8).fill(o == selected ? Theme.gold : Theme.gold.opacity(0.12)))
                            .foregroundStyle(o == selected ? Theme.black : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func picker(_ title: String, count: Int, selected: Int, color: @escaping (Int) -> UInt32, set: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(0..<count, id: \.self) { i in
                    Button {
                        set(i)
                        SoundFX.shared.play(.select)
                    } label: {
                        Rectangle()
                            .fill(Color(hex: color(i)))
                            .aspectRatio(1, contentMode: .fit)
                            .frame(maxWidth: 44)
                            .overlay(Rectangle().strokeBorder(i == selected ? Theme.gold : Theme.outline, lineWidth: i == selected ? 4 : 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title) \(i + 1)")
                    .accessibilityAddTraits(i == selected ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Level up

struct LevelUpView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    var level: Int
    @State private var shown = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("LEVEL UP!")
                .font(.system(size: 44, weight: .black, design: .rounded))
                .foregroundStyle(Theme.gold)
                .scaleEffect(shown ? 1 : 0.4)
            HeroSpriteView(look: container.creature.look, pixel: 7)
                .offset(y: shown ? 0 : 30)
            Text("Level \(level) · \(HeroMath.title(forLevel: level))").font(.title2.bold())
            let newGear = HeroMath.gear.filter { $0.stat == nil && $0.level == level }
            ForEach(newGear) { g in
                Label("Unlocked: \(g.name)", systemImage: "gift.fill").foregroundStyle(Theme.gold)
            }
            Text("Everything you did counted. Keep going lah.").font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Button("Let's go") { dismiss() }
                .buttonStyle(PixelButtonStyle(fill: Theme.gold, foreground: Theme.black))
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Theme.background)
        .task {
            withAnimation(.spring(duration: 0.6, bounce: 0.5)) { shown = true }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            SoundFX.shared.play(.levelUp)
        }
    }
}
