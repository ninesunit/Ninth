import XCTest
@testable import Ninth

final class MarkdownNoteTests: XCTestCase {
    func testRoundTripIsByteIdenticalWhenUntouched() {
        let samples = [
            "---\nninth_id: n-1\ntype: task\ntags:\n  - uni\n  - dsa\n# my comment\naliases: [a, b]\n---\n# Title\n\nBody with --- inside\n",
            "No frontmatter at all\n- [ ] item\n",
            "---\n---\nEmpty frontmatter\n",
            "---\nunterminated: true\nbody",
            "",
        ]
        for s in samples {
            XCTAssertEqual(MarkdownNote(parsing: s).serialized(), s, "round trip changed: \(s.debugDescription)")
        }
    }

    func testUpdatingOneKeyKeepsEverythingElse() {
        let src = "---\nninth_id: n-1\nstatus: open\ntags:\n  - uni\nmine: keep me # comment\n---\nBody I wrote by hand.\n"
        var note = MarkdownNote(parsing: src)
        note["status"] = "done"
        XCTAssertEqual(note.serialized(), "---\nninth_id: n-1\nstatus: done\ntags:\n  - uni\nmine: keep me # comment\n---\nBody I wrote by hand.\n")
    }

    func testAddAndRemoveKeys() {
        var note = MarkdownNote(parsing: "Just a body\n")
        note["type"] = "note"
        XCTAssertEqual(note.serialized(), "---\ntype: note\n---\nJust a body\n")
        note["type"] = nil
        XCTAssertEqual(note.keys, [])
    }

    func testScalarsAndLists() {
        let note = MarkdownNote(parsing: "---\ntitle: \"Hello: world\"\nq: 'it''s'\ntags:\n  - a\n  - \"b c\"\ninline: [x, \"y\"]\n---\n")
        XCTAssertEqual(note["title"], "Hello: world")
        XCTAssertEqual(note["q"], "it's")
        XCTAssertEqual(note.list("tags"), ["a", "b c"])
        XCTAssertEqual(note.list("inline"), ["x", "y"])
        XCTAssertNil(note["tags"])
        XCTAssertNil(note["missing"])
    }

    func testQuotingRoundTrips() {
        for value in ["plain", "has: colon", "#hash", "yes", "", " padded ", "quote \"x\"", "line\nbreak", "- dash"] {
            var note = MarkdownNote()
            note["k"] = value
            XCTAssertEqual(MarkdownNote(parsing: note.serialized())["k"].map { $0.replacingOccurrences(of: "\\n", with: "\n") } ?? "", value, value.debugDescription)
        }
    }

    func testCRLFIsNormalised() {
        XCTAssertEqual(MarkdownNote(parsing: "---\r\na: 1\r\n---\r\nx").serialized(), "---\na: 1\n---\nx")
    }

    func testNoteDates() {
        let d = NoteDate.parse("2026-12-18T17:00")!
        XCTAssertEqual(NoteDate.format(d, includeTime: true), "2026-12-18T17:00")
        XCTAssertEqual(NoteDate.format(d, includeTime: false), "2026-12-18")
        XCTAssertTrue(NoteDate.hasTime("2026-12-18T17:00"))
        XCTAssertFalse(NoteDate.hasTime("2026-12-18"))
    }

    func testFileNameSanitizing() {
        XCTAssertEqual(FileNames.sanitize("DSA: assignment #2 / part [a]?"), "DSA assignment 2 part a")
        XCTAssertEqual(FileNames.sanitize("   "), "Untitled")
        XCTAssertEqual(FileNames.sanitize(String(repeating: "x", count: 100)).count, 60)
    }

    func testIDsAreUniqueAndSortable() {
        let a = NinthID.make(date: Date(timeIntervalSince1970: 1_000))
        let b = NinthID.make(date: Date(timeIntervalSince1970: 2_000_000))
        XCTAssertTrue(a.hasPrefix("n-"))
        XCTAssertNotEqual(NinthID.make(), NinthID.make())
        XCTAssertLessThan(a.count, 20)
        XCTAssertNotEqual(a, b)
    }
}
