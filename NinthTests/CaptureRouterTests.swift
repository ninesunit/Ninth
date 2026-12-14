import XCTest
@testable import Ninth

final class CaptureRouterTests: XCTestCase {
    struct Fixture: Decodable {
        var text: String
        var kind: String
        var hasDue: Bool?
        var subject: String?
        var amount: String?
        var people: [String]?
        var inbox: Bool?
    }

    private func loadFixtures() throws -> [Fixture] {
        let url = try XCTUnwrap(Bundle(for: CaptureRouterTests.self).url(forResource: "capture_routes", withExtension: "json"))
        return try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: url))
    }

    /// Every fixture in NinthTests/AIFixtures must route correctly with the real
    /// (NSDataDetector) date detection. Add a line there for every misroute Nines reports.
    func testFixturesRouteCorrectly() throws {
        let router = CaptureRouter()
        var failures: [String] = []
        for f in try loadFixtures() {
            let d = router.route(f.text)
            if d.kind.rawValue != f.kind { failures.append("\"\(f.text)\" → \(d.kind.rawValue), expected \(f.kind)") }
            if let hasDue = f.hasDue, (d.due != nil) != hasDue { failures.append("\"\(f.text)\" due=\(String(describing: d.due)), expected hasDue \(hasDue)") }
            if let s = f.subject, d.subject != s { failures.append("\"\(f.text)\" subject \(d.subject ?? "nil"), expected \(s)") }
            if let a = f.amount, d.amount != Decimal(string: a) { failures.append("\"\(f.text)\" amount \(String(describing: d.amount)), expected \(a)") }
            if let p = f.people, d.people != p { failures.append("\"\(f.text)\" people \(d.people), expected \(p)") }
            if let inbox = f.inbox, (d.confidence < CaptureRouter.inboxThreshold) != inbox { failures.append("\"\(f.text)\" confidence \(d.confidence), expected inbox \(inbox)") }
        }
        XCTAssertTrue(failures.isEmpty, "Misroutes:\n" + failures.joined(separator: "\n"))
    }

    func testSlangNormalisation() {
        XCTAssertEqual(CaptureRouter.normalizeSlang("call mum tmr nite"), "call mum tomorrow night")
        XCTAssertEqual(CaptureRouter.normalizeSlang("atmr stays"), "atmr stays")
    }

    func testTitleDropsReminderPrefixAndDate() {
        var router = CaptureRouter()
        router.detectDate = { text, _ in
            guard let r = text.range(of: "tomorrow") else { return nil }
            return .init(date: Date(), hasTime: false, range: r)
        }
        let d = router.route("remind me to buy a phone charger tomorrow")
        XCTAssertEqual(d.title, "Buy a phone charger")
        XCTAssertEqual(d.kind, .task)
    }

    func testAmountFormats() {
        XCTAssertEqual(CaptureRouter.extractAmount("RM 7.50 teh tarik"), Decimal(string: "7.50"))
        XCTAssertEqual(CaptureRouter.extractAmount("12 ringgit"), 12)
        XCTAssertEqual(CaptureRouter.extractAmount("$3"), 3)
        XCTAssertNil(CaptureRouter.extractAmount("room 3"))
    }

    func testSubjectExtraction() {
        XCTAssertEqual(CaptureRouter.extractSubject("TSE2231 lab"), "TSE2231")
        XCTAssertEqual(CaptureRouter.extractSubject("OK so DSA quiz"), "DSA")
        XCTAssertNil(CaptureRouter.extractSubject("I paid RM5 at 5 PM"))
    }
}
