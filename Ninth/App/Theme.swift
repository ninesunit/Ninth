import SwiftUI

/// One aesthetic everywhere (ADR-0011): the creatures are pixel art; the UI around them uses
/// the same palette, flat colours and crisp dark outlines, with normal readable fonts.
/// Palette shared with Long Distance (`scripts/art/pixelart.py`).
enum Theme {
    // MARK: Palette
    static let cream = Color(hex: 0xFFF4E0)
    static let paper = Color(hex: 0xFBF3DF)
    static let pink = Color(hex: 0xF6B3C4)
    static let rose = Color(hex: 0xE8718F)
    static let butter = Color(hex: 0xFFD97D)
    static let gold = Color(hex: 0xF4C24F)
    static let orange = Color(hex: 0xF6A05A)
    static let mint = Color(hex: 0xA6E6C8)
    static let green = Color(hex: 0x74C77F)
    static let dgreen = Color(hex: 0x3F8A5C)
    static let sky = Color(hex: 0x9FD2F5)
    static let blue = Color(hex: 0x5F95E0)
    static let navy = Color(hex: 0x3C4B91)
    static let lavender = Color(hex: 0xCFC6E2)
    static let purple = Color(hex: 0x9B7FD6)
    static let grape = Color(hex: 0x6D55B0)
    static let stone = Color(hex: 0x9C97A8)
    static let ink = Color(hex: 0x3A2E4A)
    static let black = Color(hex: 0x231A2E)

    static let accent = Color("AccentColor")
    static let mind = purple
    static let body = green
    static let spark = rose
    static let bond = gold

    static func color(for stat: CreatureStat) -> Color {
        switch stat {
        case .mind: mind
        case .body: body
        case .spark: spark
        case .bond: bond
        }
    }

    static func lineColor(_ name: String) -> Color {
        switch name {
        case "purple": purple
        case "green": green
        case "rose": rose
        case "blue": blue
        case "gold": gold
        default: accent
        }
    }

    // MARK: Surfaces
    static let background = Color(light: Color(hex: 0xFFF8EC), dark: Color(hex: 0x1B1424))
    static let cardBackground = Color(light: .white, dark: Color(hex: 0x2A2136))
    static let outline = Color(light: black, dark: Color(hex: 0x5A4C6E))
    static let cornerRadius: CGFloat = 10
    static let outlineWidth: CGFloat = 2

    static func color(for status: ProbeResult.Status) -> Color {
        switch status {
        case .pass: .green
        case .warn: .orange
        case .fail: .red
        case .info: .secondary
        }
    }

    static func color(for kind: CaptureKind) -> Color {
        switch kind {
        case .deadline: rose
        case .task: blue
        case .event: purple
        case .expense: gold
        case .workout: green
        case .food, .place: orange
        case .songIdea, .idea: pink
        case .journal, .person: lavender
        case .note: stone
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }

    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })
    }
}

/// Flat card: hard offset "pixel" shadow, solid fill, crisp outline, optional accent stripe.
/// Layers are drawn explicitly back-to-front (shadow → fill → content → outline).
struct CardModifier: ViewModifier {
    var tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
        content
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(Theme.outline).offset(x: 3, y: 3)
                    shape.fill(Theme.cardBackground)
                    if let tint {
                        shape.fill(tint.opacity(0.10))
                        VStack(spacing: 0) {
                            tint.frame(height: 5)
                            Spacer(minLength: 0)
                        }
                        .clipShape(shape)
                    }
                }
            }
            .overlay(shape.strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
    }
}

extension View {
    func card(tint: Color? = nil) -> some View { modifier(CardModifier(tint: tint)) }
}

/// Chunky outlined button that presses down into its shadow.
struct PixelButtonStyle: ButtonStyle {
    var fill: Color = Theme.accent
    var foreground: Color = .white
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
        let pressed = configuration.isPressed
        return configuration.label
            .font(.headline)
            .foregroundStyle(foreground)
            .padding(.vertical, 12)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .background {
                ZStack {
                    shape.fill(Theme.outline).offset(y: pressed ? 0 : 4)
                    shape.fill(fill)
                    shape.fill(.white.opacity(0.18)).mask(VStack { Rectangle().frame(height: 6); Spacer() }.padding(3))
                }
            }
            .overlay(shape.strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
            .offset(y: pressed ? 4 : 0)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(.easeOut(duration: 0.07), value: pressed)
            .sensoryFeedback(.impact(weight: .light), trigger: pressed) { _, now in now }
            .onChange(of: pressed) { _, now in if now { SoundFX.shared.play(.tap) } }
    }
}
