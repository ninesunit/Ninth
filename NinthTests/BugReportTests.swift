import XCTest
@testable import Ninth

final class BugReportTests: XCTestCase {
    private func makeReport(probe: [ProbeResult] = [], what: String = "It broke") -> BugReport {
        let build = BuildInfo(version: "0.1.0", build: "7", sha: "abc1234", deviceModel: "iPhone15,4", systemVersion: "Version 26.1")
        let entry = LogEntry(id: 1, date: Date(timeIntervalSince1970: 0), level: .error, category: "ai", message: "boom")
        return BugReport(
            build: build,
            createdAt: Date(timeIntervalSince1970: 1_765_600_000),
            whatHappened: what,
            feature: "AI Lab",
            steps: "",
            probe: probe,
            modelStatus: "- Loaded: no",
            memory: MemorySnapshot(physicalBytes: 6_000_000_000, footprintBytes: 100_000_000, availableBytes: 2_900_000_000),
            thermal: "nominal",
            flags: [("flag.localLLM", true)],
            previousSessionNote: nil,
            logs: [entry]
        )
    }

    func testContainsKeySections() {
        let md = makeReport().markdown()
        XCTAssertTrue(md.hasPrefix("# Ninth bug report"))
        XCTAssertTrue(md.contains("0.1.0 (7) · abc1234"))
        XCTAssertTrue(md.contains("iPhone 15"))
        XCTAssertTrue(md.contains("## What happened\n\nIt broke"))
        XCTAssertTrue(md.contains("_Not given._"))
        XCTAssertTrue(md.contains("`flag.localLLM`: on"))
        XCTAssertTrue(md.contains("[ERROR] ai: boom"))
        XCTAssertTrue(md.contains("_Not run yet._"))
    }

    func testEmptyDescriptionPlaceholder() {
        XCTAssertTrue(makeReport(what: "   ").markdown().contains("_No description given._"))
    }

    func testProbeTableEscapesPipes() {
        let md = makeReport(probe: [ProbeResult(id: "x", title: "X", status: .fail, detail: "a|b\nc")]).markdown()
        XCTAssertTrue(md.contains("| X | ❌ fail | a/b c |"))
    }

    func testFileNameUsesMalaysiaTime() {
        // 1_765_600_000 = 2025-12-13 04:26:40 UTC = 12:26:40 in Kuala Lumpur.
        XCTAssertEqual(makeReport().fileName, "bug-2025-12-13-122640.md")
    }
}
