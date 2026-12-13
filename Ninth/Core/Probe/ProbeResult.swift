import Foundation

/// Outcome of a single capability check.
struct ProbeResult: Identifiable, Sendable, Codable, Hashable {
    enum Status: String, Sendable, Codable, CaseIterable {
        /// Works.
        case pass
        /// Works partially or needs a permission tap later.
        case warn
        /// Blocked (entitlement missing, unavailable...). The app must degrade gracefully.
        case fail
        /// Informational only.
        case info

        var emoji: String {
            switch self {
            case .pass: "✅"
            case .warn: "⚠️"
            case .fail: "❌"
            case .info: "ℹ️"
            }
        }
    }

    var id: String
    var title: String
    var status: Status
    var detail: String
}

/// All results of one probe run, persisted per build.
struct ProbeRun: Sendable, Codable, Hashable {
    var buildKey: String
    var date: Date
    var results: [ProbeResult]

    var counts: (pass: Int, warn: Int, fail: Int) {
        (
            results.filter { $0.status == .pass }.count,
            results.filter { $0.status == .warn }.count,
            results.filter { $0.status == .fail }.count
        )
    }

    var oneLineSummary: String {
        let c = counts
        return "\(c.pass) ok · \(c.warn) heads-up · \(c.fail) blocked"
    }
}
