import XCTest
import Compression
@testable import Ninth

final class UniImportTests: XCTestCase {
    let plan = """
    MULTIMEDIA UNIVERSITY
    TEACHING PLAN
    Subject Code: TDS3651
    Subject Name: DATA STRUCTURES AND ALGORITHMS
    Week 1: Introduction and complexity
    Week 2 - Arrays and linked lists
    Week 3: Stacks and queues
    Assessment Breakdown
    Assignment 1        20%     Week 6
    Quiz                10%
    Mid-term Test       20%     Week 7
    Final Examination   50%
    Total               100%
    """

    func testCodesAndName() {
        XCTAssertEqual(TeachingPlanParser.codes(in: plan), ["TDS3651"])
        XCTAssertEqual(TeachingPlanParser.name(for: "TDS3651", in: plan), "Data Structures and Algorithms")
    }

    func testAssessments() {
        let start = NoteDate.parse("2026-11-16")!     // a Monday
        let a = TeachingPlanParser.assessments(in: plan, chapterStart: start)
        XCTAssertEqual(a.map(\.name), ["Assignment 1", "Quiz", "Mid-term Test", "Final Examination"])
        XCTAssertEqual(a.map(\.weight), [20, 10, 20, 50])
        XCTAssertEqual(a.map(\.isFinal), [false, false, false, true])
        XCTAssertEqual(a[0].dueWeek, 6)
        XCTAssertEqual(NoteDate.format(a[0].due!, includeTime: false), "2026-12-25")   // Friday of week 6
        XCTAssertNil(a[3].due)
    }

    func testWeeklyTopicsAndClassify() {
        let t = TeachingPlanParser.weeklyTopics(in: plan)
        XCTAssertEqual(t.map(\.week), [1, 2, 3])
        XCTAssertEqual(t[2].topic, "Stacks and queues")
        XCTAssertEqual(TeachingPlanParser.classify(path: "TDS3651/plan.pdf", text: plan), .teachingPlan)
        XCTAssertEqual(TeachingPlanParser.classify(path: "TDS3651/Lecture 3.pdf", text: "Stacks push pop"), .material)
        XCTAssertEqual(TeachingPlanParser.classify(path: "a.pdf", text: "Assignment 2. Submission due 5 Dec"), .brief)
    }

    func testOfficeXMLText() {
        let xml = "<w:document><w:body><w:p><w:r><w:t>Assignment</w:t></w:r><w:r><w:t xml:space=\"preserve\"> 1 &amp; 2</w:t></w:r></w:p><w:p><w:r><w:t>Due Week 6</w:t></w:r></w:p></w:body></w:document>"
        XCTAssertEqual(DocumentText.xmlText(xml, paragraphTag: "w:p", textTag: "w:t"), "Assignment 1 & 2\nDue Week 6")
    }

    func testZipReaderStoredAndDeflate() throws {
        let content = Data(String(repeating: "hello ninth ", count: 50).utf8)
        // Raw DEFLATE via the Compression framework, same as ZIP method 8.
        var compressed = Data(count: content.count + 512)
        let n = compressed.withUnsafeMutableBytes { dst in
            content.withUnsafeBytes { src in
                compression_encode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, content.count + 512,
                                          src.bindMemory(to: UInt8.self).baseAddress!, content.count, nil, COMPRESSION_ZLIB)
            }
        }
        compressed = compressed.prefix(n)
        let zip = Self.makeZip([("a.txt", 0, content, content), ("word/document.xml", 8, compressed, content)])
        let reader = ZipReader(data: zip)
        XCTAssertEqual(reader.entries().map(\.name), ["a.txt", "word/document.xml"])
        XCTAssertEqual(reader.read(named: "a.txt"), content)
        XCTAssertEqual(reader.read(named: "word/document.xml"), content)
    }

    /// Builds a minimal ZIP (no CRC checks in our reader).
    static func makeZip(_ files: [(String, UInt16, Data, Data)]) -> Data {
        func le16(_ v: Int) -> [UInt8] { [UInt8(v & 0xff), UInt8((v >> 8) & 0xff)] }
        func le32(_ v: Int) -> [UInt8] { [UInt8(v & 0xff), UInt8((v >> 8) & 0xff), UInt8((v >> 16) & 0xff), UInt8((v >> 24) & 0xff)] }
        var out: [UInt8] = [], central: [UInt8] = []
        for (name, method, payload, original) in files {
            let offset = out.count
            let nameBytes = Array(name.utf8)
            out += le32(0x0403_4B50) + le16(20) + le16(0) + le16(Int(method)) + le16(0) + le16(0) + le32(0)
            out += le32(payload.count) + le32(original.count) + le16(nameBytes.count) + le16(0) + nameBytes + Array(payload)
            central += le32(0x0201_4B50) + le16(20) + le16(20) + le16(0) + le16(Int(method)) + le16(0) + le16(0) + le32(0)
            central += le32(payload.count) + le32(original.count) + le16(nameBytes.count) + le16(0) + le16(0) + le16(0) + le16(0) + le32(0) + le32(offset) + nameBytes
        }
        let cdOffset = out.count
        out += central
        out += le32(0x0605_4B50) + le16(0) + le16(0) + le16(files.count) + le16(files.count) + le32(central.count) + le32(cdOffset) + le16(0)
        return Data(out)
    }

    func testClassChanges() {
        let now = NoteDate.parse("2026-12-14T08:00")!
        func s(_ k: String, _ t: String, _ d: String, _ l: String? = "CQAR1001") -> ClassChangeDetector.Snapshot {
            .init(key: k, title: t, start: NoteDate.parse(d)!, location: l)
        }
        let old = [s("a", "TDS3651 Lecture", "2026-12-15T10:00"), s("b", "TOP2231 Tutorial", "2026-12-16T14:00"),
                   s("c", "TDS3651 Lab", "2026-12-17T09:00"), s("z", "Past class", "2026-12-13T09:00")]
        let new = [s("a", "TDS3651 Lecture", "2026-12-15T11:00"),               // moved
                   s("c", "CANCELLED: TDS3651 Lab", "2026-12-17T09:00"),         // cancelled by title
                   s("d", "Replacement class TOP2231", "2026-12-19T09:00")]      // b gone → cancelled; d new replacement
        let changes = ClassChangeDetector.diff(old: old, new: new, now: now)
        XCTAssertEqual(changes.count, 4)
        XCTAssertTrue(changes.contains { if case .moved(let a, _) = $0 { return a.key == "a" }; return false })
        XCTAssertTrue(changes.contains { if case .cancelled(let a) = $0 { return a.key == "b" }; return false })
        XCTAssertTrue(changes.contains { if case .cancelled(let a) = $0 { return a.key == "c" }; return false })
        XCTAssertTrue(changes.contains { if case .added(let a, let r) = $0 { return a.key == "d" && r }; return false })
        XCTAssertTrue(ClassChangeDetector.diff(old: old, new: old, now: now).isEmpty)
    }

    func testTomorrowBriefing() {
        let day = NoteDate.parse("2026-12-15")!
        let input = Briefing.Input(day: day, events: [(title: "TDS3651 Lab", start: NoteDate.parse("2026-12-15T08:00")!, location: "CQAR1001")],
                                   due: [(title: "DSA assignment", due: NoteDate.parse("2026-12-16T17:00")!, kind: .deadline)], creatureName: nil)
        let (title, body) = Briefing.composeTomorrow(input)
        XCTAssertEqual(title, "Tomorrow 🌙")
        XCTAssertTrue(body.contains("TDS3651 Lab at 8:00"), body)
        XCTAssertTrue(body.contains("in CQAR1001"), body)
        XCTAssertTrue(body.contains("Early start"), body)
        XCTAssertTrue(body.contains("lab coat"), body)
        XCTAssertTrue(body.contains("DSA assignment"), body)
        let next = Briefing.nextNightTarget(now: NoteDate.parse("2026-12-14T20:00")!, hour: 21, minute: 30)
        XCTAssertEqual(NoteDate.format(next, includeTime: false), "2026-12-15")
    }

    func testUpdateSourceParsing() {
        let json = """
        {"apps":[{"versions":[{"version":"0.2.40","buildVersion":"40","localizedDescription":"New stuff","downloadURL":"https://x/y.ipa"}]}]}
        """
        XCTAssertEqual(UpdateService.parse(Data(json.utf8), currentBuild: 30)?.build, 40)
        XCTAssertNil(UpdateService.parse(Data(json.utf8), currentBuild: 40))
        XCTAssertNil(UpdateService.parse(Data("nope".utf8), currentBuild: 1))
    }
}
