import Foundation

/// A chat message for the model's chat template.
struct ChatMessage: Sendable, Hashable, Codable {
    enum Role: String, Sendable, Codable { case system, user, assistant }
    var role: Role
    var content: String
}

struct GenerationOptions: Sendable, Hashable {
    var maxTokens: Int = 256
    var temperature: Float = 0.7
    var topK: Int32 = 40
    var topP: Float = 0.9
    var repeatPenalty: Float = 1.1
    var seed: UInt32 = UInt32.random(in: 0...UInt32.max - 1)
    /// Optional GBNF grammar: output is constrained to it (structured JSON for routing etc.).
    var grammar: String? = nil
}

/// Timing numbers shown in the AI lab ("tokens/sec").
struct GenerationStats: Sendable, Hashable, Codable {
    var promptTokens: Int
    var generatedTokens: Int
    var prefillSeconds: Double
    var generationSeconds: Double

    var prefillTokensPerSecond: Double { prefillSeconds > 0 ? Double(promptTokens) / prefillSeconds : 0 }
    var generationTokensPerSecond: Double { generationSeconds > 0 ? Double(generatedTokens) / generationSeconds : 0 }

    var summary: String {
        String(format: "prompt %d tok @ %.1f tok/s · output %d tok @ %.1f tok/s",
               promptTokens, prefillTokensPerSecond, generatedTokens, generationTokensPerSecond)
    }
}

enum GenerationEvent: Sendable {
    case token(String)
    case finished(GenerationStats)
}

struct LoadedModelInfo: Sendable, Hashable, Codable {
    var name: String
    var description: String
    var fileBytes: UInt64
    var parameterCount: UInt64
    var contextLength: Int32
    var gpuLayers: Int32
    var loadSeconds: Double
    var systemInfo: String
}

/// The app talks to AI only through this protocol, so the backend can be swapped
/// (bigger GGUF on a newer phone, Apple Foundation Models on a supported device...).
protocol LanguageModel: Sendable {
    func info() async -> LoadedModelInfo?
    func generate(messages: [ChatMessage], options: GenerationOptions) -> AsyncThrowingStream<GenerationEvent, Error>
    func unload() async
}

enum LanguageModelError: LocalizedError, Sendable {
    case notLoaded
    case loadFailed(String)
    case contextFailed
    case tokenizeFailed
    case promptTooLong(Int, Int32)
    case decodeFailed(Int32)
    case templateFailed

    var errorDescription: String? {
        switch self {
        case .notLoaded: "No model is loaded."
        case .loadFailed(let path): "Couldn't load the model at \(path). The file may be incomplete or not a GGUF."
        case .contextFailed: "Couldn't create the model context (likely not enough memory)."
        case .tokenizeFailed: "Couldn't tokenize the prompt."
        case .promptTooLong(let n, let ctx): "Prompt is \(n) tokens; context is only \(ctx)."
        case .decodeFailed(let code): "The model failed while thinking (code \(code))."
        case .templateFailed: "Couldn't apply the chat template."
        }
    }
}
