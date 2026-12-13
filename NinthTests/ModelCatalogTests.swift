import XCTest
@testable import Ninth

final class ModelCatalogTests: XCTestCase {
    private let sha = "6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e"

    func testParsesQuotedETag() {
        XCTAssertEqual(ModelCatalog.sha256(fromETag: "\"\(sha)\""), sha)
    }

    func testParsesWeakETagAndUppercase() {
        XCTAssertEqual(ModelCatalog.sha256(fromETag: "W/\"\(sha.uppercased())\""), sha)
    }

    func testRejectsNonSHA() {
        XCTAssertNil(ModelCatalog.sha256(fromETag: "\"abc123\""))
        XCTAssertNil(ModelCatalog.sha256(fromETag: nil))
        XCTAssertNil(ModelCatalog.sha256(fromETag: String(repeating: "z", count: 64)))
    }

    func testCatalogIsConsistent() {
        XCTAssertEqual(Set(ModelCatalog.all.map(\.id)).count, ModelCatalog.all.count)
        for spec in ModelCatalog.all {
            XCTAssertTrue(spec.fileName.hasSuffix(".gguf"), spec.id)
            XCTAssertEqual(spec.downloadURL.lastPathComponent, spec.fileName, spec.id)
            XCTAssertEqual(spec.downloadURL.host(), "huggingface.co", spec.id)
            if let pinned = spec.sha256 {
                XCTAssertEqual(ModelCatalog.sha256(fromETag: pinned), pinned, "pinned hash must be lowercase hex: \(spec.id)")
            }
        }
        XCTAssertEqual(ModelCatalog.defaultModel.id, "qwen2.5-1.5b-instruct-q4_k_m")
    }

    func testFileHasherMatchesKnownVector() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hash-\(UUID().uuidString).txt")
        try Data("abc".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try FileHasher.sha256(of: url), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testChatMLFallback() {
        let prompt = LlamaEngine.chatMLFallback([
            ChatMessage(role: .system, content: "S"),
            ChatMessage(role: .user, content: "U"),
        ])
        XCTAssertEqual(prompt, "<|im_start|>system\nS<|im_end|>\n<|im_start|>user\nU<|im_end|>\n<|im_start|>assistant\n")
    }

    func testStatsMath() {
        let stats = GenerationStats(promptTokens: 100, generatedTokens: 50, prefillSeconds: 0.5, generationSeconds: 2)
        XCTAssertEqual(stats.prefillTokensPerSecond, 200, accuracy: 0.001)
        XCTAssertEqual(stats.generationTokensPerSecond, 25, accuracy: 0.001)
        XCTAssertEqual(GenerationStats(promptTokens: 1, generatedTokens: 1, prefillSeconds: 0, generationSeconds: 0).generationTokensPerSecond, 0)
    }
}
