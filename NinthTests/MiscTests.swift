import XCTest
@testable import Ninth

final class MiscTests: XCTestCase {
    private func klDate(hour: Int) -> Date {
        var c = DateComponents()
        c.year = 2026; c.month = 12; c.day = 13; c.hour = hour; c.minute = 0
        c.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        return Calendar(identifier: .gregorian).date(from: c)!
    }

    func testGreetingByMalaysiaHour() {
        XCTAssertTrue(Greeting.line(for: klDate(hour: 8)).hasPrefix("Morning"))
        XCTAssertTrue(Greeting.line(for: klDate(hour: 14)).hasPrefix("Afternoon"))
        XCTAssertTrue(Greeting.line(for: klDate(hour: 20)).hasPrefix("Evening"))
        XCTAssertTrue(Greeting.line(for: klDate(hour: 3)).hasPrefix("Still up"))
    }

    func testProbeRunSummary() {
        let run = ProbeRun(buildKey: "k", date: Date(), results: [
            ProbeResult(id: "a", title: "A", status: .pass, detail: ""),
            ProbeResult(id: "b", title: "B", status: .pass, detail: ""),
            ProbeResult(id: "c", title: "C", status: .warn, detail: ""),
            ProbeResult(id: "d", title: "D", status: .fail, detail: ""),
            ProbeResult(id: "e", title: "E", status: .info, detail: ""),
        ])
        XCTAssertEqual(run.oneLineSummary, "2 ok · 1 heads-up · 1 blocked")
    }

    func testProbeRunRoundTripsJSON() throws {
        let run = ProbeRun(buildKey: "0.1.0-1-abc", date: Date(timeIntervalSince1970: 1000), results: [
            ProbeResult(id: "a", title: "A", status: .warn, detail: "d"),
        ])
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(ProbeRun.self, from: encoder.encode(run)), run)
    }

    func testMemorySnapshotLimit() {
        let m = MemorySnapshot(physicalBytes: 6, footprintBytes: 1, availableBytes: 2)
        XCTAssertEqual(m.estimatedLimitBytes, 3)
    }

    func testBuildInfoKeyAndDisplay() {
        let b = BuildInfo(version: "1.2.3", build: "45", sha: "deadbee", deviceModel: "iPhone15,4", systemVersion: "x")
        XCTAssertEqual(b.display, "1.2.3 (45) · deadbee")
        XCTAssertEqual(b.buildKey, "1.2.3-45-deadbee")
        XCTAssertEqual(b.deviceName, "iPhone 15")
    }
}
