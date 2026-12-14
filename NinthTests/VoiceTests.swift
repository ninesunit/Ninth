import XCTest
@testable import Ninth

final class VoiceTests: XCTestCase {
    func testTalkIntent() {
        XCTAssertTrue(TalkIntent.isQuestion("What's due this week"))
        XCTAssertTrue(TalkIntent.isQuestion("where is my next class"))
        XCTAssertTrue(TalkIntent.isQuestion("DSA quiz is on Friday?"))
        XCTAssertFalse(TalkIntent.isQuestion("Remind me to pay Nur 20 tomorrow"))
        XCTAssertFalse(TalkIntent.isQuestion("I spent 12 on lunch"))
        XCTAssertFalse(TalkIntent.isQuestion("DSA assignment due Friday 5pm"))
    }

    func testSpeakableStripsMarkdownAndCitations() {
        XCTAssertEqual(NyxVoice.speakable("**Quiz 3** is on Friday [1] 🎉"), "Quiz 3 is on Friday")
        XCTAssertEqual(NyxVoice.speakable("See [[DSA|Data Structures]] notes"), "See DSA notes")
    }

    func testUnpackVoiceZip() throws {
        // Stored (uncompressed) zip with a folder prefix: nyx-voice/tokens.txt, nyx-voice/nyx.onnx, nyx-voice/espeak-ng-data/x
        func entry(_ name: String, _ body: String, offset: Int) -> (local: Data, central: Data) {
            let n = Array(name.utf8), b = Array(body.utf8)
            var l = Data([0x50, 0x4B, 0x03, 0x04, 20, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
            func u32(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 24 & 0xFF)] }
            func u16(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF)] }
            l += u32(b.count) + u32(b.count) + u16(n.count) + u16(0) + n + b
            var c = Data([0x50, 0x4B, 0x01, 0x02, 20, 0, 20, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
            c += u32(b.count) + u32(b.count) + u16(n.count) + u16(0) + u16(0) + u16(0) + u16(0) + u32(0) + u32(offset) + n
            return (l, c)
        }
        var locals = Data(), centrals = Data()
        for (name, body) in [("nyx-voice/tokens.txt", "a 1\n"), ("nyx-voice/nyx.onnx", "model"), ("nyx-voice/espeak-ng-data/phontab", "p")] {
            let e = entry(name, body, offset: locals.count)
            locals += e.local; centrals += e.central
        }
        var eocd = Data([0x50, 0x4B, 0x05, 0x06, 0, 0, 0, 0, 3, 0, 3, 0])
        let cs = centrals.count, co = locals.count
        eocd += Data([UInt8(cs & 0xFF), UInt8(cs >> 8 & 0xFF), 0, 0, UInt8(co & 0xFF), UInt8(co >> 8 & 0xFF), 0, 0, 0, 0])
        let zip = locals + centrals + eocd
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("voice-\(UUID().uuidString)/nyx")
        XCTAssertTrue(NyxVoice.unpack(zip, to: dir))
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("tokens.txt"), encoding: .utf8), "a 1\n")
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("espeak-ng-data/phontab").path))
        XCTAssertFalse(NyxVoice.unpack(Data("not a zip".utf8), to: dir.deletingLastPathComponent().appendingPathComponent("x")))
    }
}
