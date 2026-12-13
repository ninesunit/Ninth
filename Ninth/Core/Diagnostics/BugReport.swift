import Foundation

/// Builds the Markdown bug report that Nines pastes straight into Claude Code.
/// Pure + deterministic given its inputs, so it's unit-tested.
struct BugReport: Sendable {
    var build: BuildInfo
    var createdAt: Date
    var whatHappened: String
    var feature: String
    var steps: String
    var probe: [ProbeResult]
    var modelStatus: String
    var memory: MemorySnapshot?
    var thermal: String
    var flags: [(String, Bool)]
    var previousSessionNote: String?
    var logs: [LogEntry]

    var fileName: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return "bug-\(f.string(from: createdAt)).md"
    }

    func markdown() -> String {
        var out: [String] = []
        out.append("# Ninth bug report")
        out.append("")
        out.append("- **Created:** \(LogEntry.timestampFormatter.string(from: createdAt))")
        out.append("- **App:** Ninth \(build.display)")
        out.append("- **Device:** \(build.deviceName) (`\(build.deviceModel)`), \(build.systemVersion)")
        if let memory {
            out.append("- **Memory:** \(memory.summary)")
        }
        out.append("- **Thermal:** \(thermal)")
        out.append("- **Feature:** \(feature.isEmpty ? "_not specified_" : feature)")
        out.append("")
        out.append("## What happened")
        out.append("")
        out.append(whatHappened.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "_No description given._" : whatHappened)
        out.append("")
        out.append("## Steps to reproduce")
        out.append("")
        out.append(steps.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "_Not given._" : steps)
        out.append("")
        if let previousSessionNote {
            out.append("## Previous session")
            out.append("")
            out.append(previousSessionNote)
            out.append("")
        }
        out.append("## AI model")
        out.append("")
        out.append(modelStatus)
        out.append("")
        out.append("## Capability check")
        out.append("")
        if probe.isEmpty {
            out.append("_Not run yet._")
        } else {
            out.append("| Check | Status | Detail |")
            out.append("|---|---|---|")
            for r in probe {
                out.append("| \(r.title) | \(r.status.emoji) \(r.status.rawValue) | \(r.detail.replacingOccurrences(of: "|", with: "/").replacingOccurrences(of: "\n", with: " ")) |")
            }
        }
        out.append("")
        out.append("## Feature flags")
        out.append("")
        out.append(flags.map { "- `\($0.0)`: \($0.1 ? "on" : "off")" }.joined(separator: "\n"))
        out.append("")
        out.append("## Recent logs (\(logs.count))")
        out.append("")
        out.append("```")
        out.append(contentsOf: logs.map(\.formatted))
        out.append("```")
        out.append("")
        return out.joined(separator: "\n")
    }
}
