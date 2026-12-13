import ActivityKit
import SwiftUI
import WidgetKit

/// Test Live Activity started from the capability check. Template for the
/// next-class / focus / jog activities in later phases.
struct ProbeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ProbeActivityAttributes.self) { context in
            HStack {
                Image(systemName: "oval.portrait.fill").foregroundStyle(.tint)
                VStack(alignment: .leading) {
                    Text(context.attributes.title).font(.headline)
                    Text(context.state.label).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true)
                    .monospacedDigit()
                    .font(.title3.bold())
                    .frame(width: 70)
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "oval.portrait.fill")
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.label)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true)
                        .monospacedDigit()
                        .frame(width: 56)
                }
            } compactLeading: {
                Image(systemName: "oval.portrait.fill")
            } compactTrailing: {
                Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true)
                    .monospacedDigit()
                    .frame(width: 44)
            } minimal: {
                Image(systemName: "oval.portrait.fill")
            }
        }
    }
}
