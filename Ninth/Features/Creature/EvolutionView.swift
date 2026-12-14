import SwiftUI

/// "What? Wickling is evolving!" — shown once per evolution.
struct EvolutionView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    var evolution: CreatureState.Evolution
    @State private var revealed = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Text(revealed ? "\(evolution.from) evolved into \(evolution.to)!" : "Huh? \(evolution.from) is evolving…")
                .font(.title.bold())
                .multilineTextAlignment(.center)
            if let stage = container.creature.currentStage {
                CreatureSpriteView(sprite: stage.sprite, lineColor: Theme.lineColor(container.creature.line?.color ?? ""), size: 200)
                    .brightness(revealed ? 0 : 1)
                    .scaleEffect(revealed ? 1 : 0.85)
                if revealed {
                    Text(stage.dex).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            Spacer()
            Button(revealed ? "Nice" : "…") { if revealed { dismiss() } }
                .buttonStyle(PixelButtonStyle())
                .disabled(!revealed)
        }
        .padding()
        .background(Theme.background)
        .task {
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation(.spring(duration: 0.6)) { revealed = true }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            SoundFX.shared.play(.levelUp)
        }
    }
}
