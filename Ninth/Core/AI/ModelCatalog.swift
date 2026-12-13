import Foundation

/// A downloadable GGUF model. Models are never bundled in the IPA (CLAUDE.md §3):
/// they're downloaded once into Application Support/Models or imported from Files.
struct ModelSpec: Identifiable, Sendable, Codable, Hashable {
    var id: String
    var displayName: String
    var fileName: String
    var downloadURL: URL
    /// Pinned SHA256 (lowercase hex), from the "Model hashes" workflow (Hugging Face API).
    /// When nil, the hash Hugging Face reports in the download (X-Linked-Etag) is used.
    var sha256: String?
    /// Approximate size, for the "this will download X" prompt.
    var approxBytes: Int64
    var contextLength: Int32
    var note: String

    var localURL: URL { Paths.models.appendingPathComponent(fileName) }
}

enum ModelCatalog {
    static let qwen15 = ModelSpec(
        id: "qwen2.5-1.5b-instruct-q4_k_m",
        displayName: "Qwen2.5 1.5B Instruct (Q4_K_M)",
        fileName: "qwen2.5-1.5b-instruct-q4_k_m.gguf",
        downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf")!,
        sha256: "6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e",
        approxBytes: 1_117_320_736,
        contextLength: 4096,
        note: "Default. Best quality that comfortably fits an iPhone 15."
    )

    static let llama1b = ModelSpec(
        id: "llama-3.2-1b-instruct-q4_k_m",
        displayName: "Llama 3.2 1B Instruct (Q4_K_M)",
        fileName: "Llama-3.2-1B-Instruct-Q4_K_M.gguf",
        downloadURL: URL(string: "https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf")!,
        sha256: "6f85a640a97cf2bf5b8e764087b1e83da0fdb51d7c9fab7d0fece9385611df83",
        approxBytes: 807_694_464,
        contextLength: 4096,
        note: "Fallback if memory is tight."
    )

    static let qwen05 = ModelSpec(
        id: "qwen2.5-0.5b-instruct-q4_k_m",
        displayName: "Qwen2.5 0.5B Instruct (Q4_K_M)",
        fileName: "qwen2.5-0.5b-instruct-q4_k_m.gguf",
        downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf")!,
        sha256: "74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db",
        approxBytes: 491_400_032,
        contextLength: 4096,
        note: "Tiny and fast. Good for quick tests; weaker answers."
    )

    static let all: [ModelSpec] = [qwen15, llama1b, qwen05]
    static let defaultModel = qwen15

    static func spec(id: String) -> ModelSpec? { all.first { $0.id == id } }

    /// Normalises an ETag / X-Linked-Etag header into a bare lowercase SHA256, if it is one.
    /// Hugging Face sends `"<sha256>"` (quoted, sometimes with a W/ prefix) for LFS files.
    static func sha256(fromETag raw: String?) -> String? {
        guard var value = raw?.trimmingCharacters(in: .whitespaces) else { return nil }
        if value.hasPrefix("W/") { value.removeFirst(2) }
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        value = value.lowercased()
        let isHex = value.count == 64 && value.allSatisfy { $0.isHexDigit }
        return isHex ? value : nil
    }
}
