import XCTest
@testable import Ninth

final class LogRingBufferTests: XCTestCase {
    func testKeepsOnlyCapacity() {
        let buffer = LogRingBuffer(capacity: 3)
        for i in 0..<5 { buffer.append(level: .info, category: "t", message: "m\(i)") }
        XCTAssertEqual(buffer.snapshot().map(\.message), ["m2", "m3", "m4"])
    }

    func testSnapshotLastN() {
        let buffer = LogRingBuffer(capacity: 10)
        for i in 0..<5 { buffer.append(level: .info, category: "t", message: "m\(i)") }
        XCTAssertEqual(buffer.snapshot(last: 2).map(\.message), ["m3", "m4"])
        XCTAssertEqual(buffer.snapshot(last: 50).count, 5)
    }

    func testIDsAreUniqueAndIncreasing() {
        let buffer = LogRingBuffer(capacity: 10)
        let a = buffer.append(level: .info, category: "t", message: "a")
        let b = buffer.append(level: .error, category: "t", message: "b")
        XCTAssertLessThan(a.id, b.id)
    }

    func testConcurrentAppendsDoNotCrash() {
        let buffer = LogRingBuffer(capacity: 100)
        DispatchQueue.concurrentPerform(iterations: 1_000) { i in
            buffer.append(level: .debug, category: "c", message: "\(i)")
        }
        XCTAssertEqual(buffer.snapshot().count, 100)
    }
}
