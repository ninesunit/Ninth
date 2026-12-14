import SwiftUI

/// Draws a creature sprite crisp (nearest-neighbour, integer-ish scaling, never blurry).
/// If the real art isn't in the asset catalog yet, draws a pixel placeholder in the
/// line's colour so nothing waits on art (CLAUDE.md §13).
struct CreatureSpriteView: View {
    var sprite: String
    var lineColor: Color
    var size: CGFloat = 160
    var animated: Bool = true

    /// Native size of the biggest sprites (final forms).
    static let referencePixels: CGFloat = 64

    @State private var bob = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Group {
            if let image = UIImage(named: sprite) {
                // Scale against a 64 px reference so babies stay smaller than final forms, rounded
                // down to whole *device* pixels (e.g. 4/3 pt on a 3× screen) so every art pixel
                // is the same size — no lumpy pixels.
                let k = max(1 / displayScale, floor(size / CreatureSpriteView.referencePixels * displayScale) / displayScale)
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.none)
                    .antialiased(false)
                    .frame(width: image.size.width * k, height: image.size.height * k)
                    .accessibilityHidden(true)
            } else {
                PixelPlaceholder(color: lineColor)
            }
        }
        .frame(width: size, height: size, alignment: .bottom)
        .offset(y: bob ? -size * 0.03 : size * 0.02)
        .onAppear {
            guard animated, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { bob = true }
        }
    }
}

/// 16×16 placeholder creature: a round blob with eyes, outline and 2-step shading.
struct PixelPlaceholder: View {
    var color: Color

    // . clear, o outline, b body, l light, d dark, w white, e eye
    static let grid: [String] = [
        "................",
        ".....oooooo.....",
        "....obbbbbbo....",
        "...obllbbbbbo...",
        "..obllbbbbbbbo..",
        "..obbbbbbbbbbo..",
        ".obbwebbbbwebbo.",
        ".obbeebbbbeebbo.",
        ".obbbbbbbbbbbbo.",
        ".obbbbboobbbbdo.",
        ".obbbbbbbbbbbdo.",
        "..obbbbbbbbbddo.",
        "..odbbbbbbbddo..",
        "...oddbbbbddo...",
        "....oo.oo.oo....",
        "................",
    ]

    var body: some View {
        Canvas { ctx, size in
            let n = CGFloat(Self.grid.count)
            let px = floor(min(size.width, size.height) / n)
            let ox = (size.width - px * n) / 2, oy = (size.height - px * n) / 2
            for (y, row) in Self.grid.enumerated() {
                for (x, ch) in row.enumerated() {
                    let fill: Color?
                    switch ch {
                    case "o", "e": fill = Theme.black
                    case "b": fill = color
                    case "l": fill = .white.opacity(0.55)
                    case "d": fill = Theme.black.opacity(0.25)
                    case "w": fill = .white
                    default: fill = nil
                    }
                    guard let fill else { continue }
                    let rect = CGRect(x: ox + CGFloat(x) * px, y: oy + CGFloat(y) * px, width: px, height: px)
                    if ch == "l" || ch == "d" { ctx.fill(Path(rect), with: .color(color)) }
                    ctx.fill(Path(rect), with: .color(fill))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
