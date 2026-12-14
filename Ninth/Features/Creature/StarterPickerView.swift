import SwiftUI

/// First launch: pick 1 of 3 starters (CLAUDE.md §6.2). Can't be undone — but it never dies
/// and never loses progress either.
struct StarterPickerView: View {
    @Environment(AppContainer.self) private var container
    @State private var selected: String?
    @State private var nickname = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("Pick your partner")
                    .font(.largeTitle.bold())
                    .padding(.top, 24)
                Text("It grows from what you actually do — study, move, make stuff. It never dies and never loses progress.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                ForEach(container.creature.catalog.lines) { line in
                    starterCard(line)
                }

                if let selected, let line = container.creature.catalog.line(selected), let first = line.stages.first {
                    TextField("Nickname (optional) — default \(first.name)", text: $nickname)
                        .textInputAutocapitalization(.words)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.cardBackground))
                        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
                    Button("Hatch \(nickname.isEmpty ? first.name : nickname)!") {
                        container.creature.chooseStarter(selected, nickname: nickname)
                    }
                    .buttonStyle(PixelButtonStyle(fill: Theme.lineColor(line.color)))
                }
            }
            .padding()
        }
        .background(Theme.background)
    }

    private func starterCard(_ line: CreatureCatalog.Line) -> some View {
        let first = line.stages.first
        let isSelected = selected == line.id
        return Button {
            withAnimation(.snappy) { selected = line.id }
        } label: {
            HStack(spacing: 16) {
                CreatureSpriteView(sprite: first?.sprite ?? "", lineColor: Theme.lineColor(line.color), size: 88, animated: isSelected)
                VStack(alignment: .leading, spacing: 4) {
                    Text(first?.name ?? line.theme).font(.title2.bold())
                    Text(line.theme.uppercased()).font(.caption.weight(.heavy)).foregroundStyle(Theme.lineColor(line.color))
                    Text(line.blurb).font(.subheadline)
                    if let dex = first?.dex, !dex.isEmpty {
                        Text(dex).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .card(tint: isSelected ? Theme.lineColor(line.color) : nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
