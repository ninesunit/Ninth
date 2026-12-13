import SwiftUI

/// Placeholder palette until the UI vibe is decided (CLAUDE.md §15.4).
/// Everything colour-related should come from here so restyling is one file.
enum Theme {
    static let accent = Color("AccentColor")
    static let mind = Color(red: 0.45, green: 0.55, blue: 1.0)
    static let body = Color(red: 0.25, green: 0.8, blue: 0.55)
    static let spark = Color(red: 1.0, green: 0.55, blue: 0.35)

    static let cardBackground = Color(.secondarySystemBackground)
    static let cornerRadius: CGFloat = 20

    static func color(for status: ProbeResult.Status) -> Color {
        switch status {
        case .pass: .green
        case .warn: .orange
        case .fail: .red
        case .info: .secondary
        }
    }
}

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }
}
