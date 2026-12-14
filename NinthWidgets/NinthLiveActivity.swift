import ActivityKit
import SwiftUI
import WidgetKit

/// Next class / focus / jog countdowns with the creature sprite (bundled in this extension).
struct NinthLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NinthActivityAttributes.self) { context in
            let s = context.state
            HStack(spacing: 12) {
                sprite(s.sprite, size: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label(context.attributes.kind)).font(.caption2.weight(.heavy)).foregroundStyle(Color(hex: s.accentHex))
                    Text(s.title).font(.headline).lineLimit(1)
                    if !s.subtitle.isEmpty { Text(s.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer()
                timer(s)
                    .monospacedDigit()
                    .font(.title2.bold())
                    .frame(width: 84, alignment: .trailing)
            }
            .padding()
            .activityBackgroundTint(Color(hex: 0x1B1424))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { sprite(s.sprite, size: 44) }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(s.title).font(.headline).lineLimit(1)
                        if !s.subtitle.isEmpty { Text(s.subtitle).font(.caption).lineLimit(1) }
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timer(s).monospacedDigit().frame(width: 64)
                }
            } compactLeading: {
                sprite(s.sprite, size: 22)
            } compactTrailing: {
                timer(s).monospacedDigit().frame(width: 48)
                    .foregroundStyle(Color(hex: s.accentHex))
            } minimal: {
                sprite(s.sprite, size: 20)
            }
        }
    }

    @ViewBuilder
    private func timer(_ s: NinthActivityAttributes.ContentState) -> some View {
        if s.countsUp == true {
            Text(timerInterval: s.start...Date.distantFuture, countsDown: false)
        } else {
            Text(timerInterval: Date()...max(Date(), s.end), countsDown: true)
        }
    }

    private func label(_ kind: NinthActivityAttributes.Kind) -> String {
        switch kind {
        case .nextClass: "NEXT CLASS"
        case .focus: "FOCUS"
        case .jog: "RUN"
        case .rest: "REST"
        }
    }

    @ViewBuilder
    private func sprite(_ name: String, size: CGFloat) -> some View {
        if let look = HeroLook(code: name) {
            HeroSpriteView(look: look, pixel: size / CGFloat(HeroSprite.height))
                .frame(width: size, height: size)
        } else if UIImage(named: name) != nil {
            Image(name).resizable().interpolation(.none).scaledToFit().frame(width: size, height: size)
        } else {
            Image(systemName: "sparkles").frame(width: size, height: size)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}
