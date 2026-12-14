import Foundation
import llama

/// llama.cpp-backed `LanguageModel`. All llama.cpp calls happen on one dedicated
/// serial queue (the actor's executor), so inference never blocks the UI or the
/// Swift cooperative thread pool.
actor LlamaEngine: LanguageModel {
    struct LoadOptions: Sendable {
        var contextLength: Int32 = 4096
        var batchSize: Int32 = 512
        /// -1 = offload every layer to the GPU (Metal); 0 = CPU only.
        var gpuLayers: Int32 = -1
        var threads: Int32 = LlamaEngine.recommendedThreads
    }

    /// A16 has 2 performance + 4 efficiency cores; llama.cpp is fastest on the P-cores.
    static let recommendedThreads: Int32 = {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        return Int32(max(1, min(4, cores - 2)))
    }()

    private static let backend: Void = {
        llama_backend_init()
        llama_log_set({ level, text, _ in
            guard let text else { return }
            let message = String(cString: text).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !message.isEmpty else { return }
            if level == GGML_LOG_LEVEL_ERROR {
                Log.error(message, category: "llama")
            } else if level == GGML_LOG_LEVEL_WARN {
                Log.warning(message, category: "llama")
            }
        }, nil)
    }()

    private let queue = DispatchSerialQueue(label: "com.ninesunit.ninth.llama", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Owns the llama.cpp pointers and frees them when released. Only touched on the
    /// actor's queue; @unchecked Sendable so the actor's deinit doesn't need to reach in.
    private final class Handles: @unchecked Sendable {
        var model: OpaquePointer?
        var context: OpaquePointer?
        var vocab: OpaquePointer?

        func free() {
            if let context { llama_free(context) }
            if let model { llama_model_free(model) }
            context = nil
            model = nil
            vocab = nil
        }

        deinit { free() }
    }

    private let handles = Handles()
    private var model: OpaquePointer? {
        get { handles.model }
        set { handles.model = newValue }
    }
    private var context: OpaquePointer? {
        get { handles.context }
        set { handles.context = newValue }
    }
    private var vocab: OpaquePointer? {
        get { handles.vocab }
        set { handles.vocab = newValue }
    }
    private var loadedInfo: LoadedModelInfo?
    private var batchSize: Int32 = 512

    init() {}

    // MARK: - Loading

    func load(path: String, name: String, options: LoadOptions) throws -> LoadedModelInfo {
        _ = LlamaEngine.backend
        unloadSync()

        let start = Date()
        var modelParams = llama_model_default_params()
        modelParams.n_gpu_layers = options.gpuLayers

        guard let model = llama_model_load_from_file(path, modelParams) else {
            throw LanguageModelError.loadFailed((path as NSString).lastPathComponent)
        }

        var ctxParams = llama_context_default_params()
        ctxParams.n_ctx = UInt32(options.contextLength)
        ctxParams.n_batch = UInt32(options.batchSize)
        ctxParams.n_threads = options.threads
        ctxParams.n_threads_batch = options.threads

        guard let context = llama_init_from_model(model, ctxParams) else {
            llama_model_free(model)
            throw LanguageModelError.contextFailed
        }

        self.model = model
        self.context = context
        self.vocab = llama_model_get_vocab(model)
        self.batchSize = options.batchSize

        var descBuffer = [CChar](repeating: 0, count: 256)
        _ = llama_model_desc(model, &descBuffer, descBuffer.count)
        let fileBytes = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.uint64Value ?? 0

        let info = LoadedModelInfo(
            name: name,
            description: String(cString: descBuffer),
            fileBytes: fileBytes,
            parameterCount: llama_model_n_params(model),
            contextLength: options.contextLength,
            gpuLayers: options.gpuLayers,
            loadSeconds: Date().timeIntervalSince(start),
            systemInfo: String(cString: llama_print_system_info())
        )
        loadedInfo = info
        return info
    }

    func info() async -> LoadedModelInfo? { loadedInfo }

    func unload() async { unloadSync() }

    private func unloadSync() {
        handles.free()
        loadedInfo = nil
    }

    // MARK: - Generation

    nonisolated func generate(messages: [ChatMessage], options: GenerationOptions) -> AsyncThrowingStream<GenerationEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await self.run(messages: messages, options: options, continuation: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(
        messages: [ChatMessage],
        options: GenerationOptions,
        continuation: AsyncThrowingStream<GenerationEvent, Error>.Continuation
    ) throws {
        guard let model, let context, let vocab else { throw LanguageModelError.notLoaded }

        let prompt = try applyChatTemplate(model: model, messages: messages)
        var tokens = try tokenize(vocab: vocab, text: prompt)
        let nCtx = Int32(llama_n_ctx(context))
        guard Int32(tokens.count) + 8 < nCtx else {
            throw LanguageModelError.promptTooLong(tokens.count, nCtx)
        }

        // Fresh conversation every call (Phase 0: no KV-cache reuse yet).
        llama_memory_clear(llama_get_memory(context), true)

        let sampler = makeSampler(vocab: vocab, options: options)
        defer { llama_sampler_free(sampler) }

        // Prefill: feed the prompt in chunks of batchSize.
        let prefillStart = Date()
        var offset = 0
        while offset < tokens.count {
            try Task.checkCancellation()
            let count = min(Int(batchSize), tokens.count - offset)
            let rc = tokens.withUnsafeMutableBufferPointer { buffer in
                llama_decode(context, llama_batch_get_one(buffer.baseAddress! + offset, Int32(count)))
            }
            guard rc == 0 else { throw LanguageModelError.decodeFailed(rc) }
            offset += count
        }
        let prefillSeconds = Date().timeIntervalSince(prefillStart)

        // Generate.
        let genStart = Date()
        var generated = 0
        var pendingBytes: [UInt8] = []
        let budget = min(options.maxTokens, Int(nCtx) - tokens.count - 1)

        while generated < budget {
            try Task.checkCancellation()
            var token = llama_sampler_sample(sampler, context, -1)
            if llama_vocab_is_eog(vocab, token) { break }
            generated += 1

            pendingBytes.append(contentsOf: piece(vocab: vocab, token: token))
            if let text = String(bytes: pendingBytes, encoding: .utf8) {
                continuation.yield(.token(text))
                pendingBytes.removeAll(keepingCapacity: true)
            } else if pendingBytes.count > 8 {
                // Not valid UTF-8 even after several bytes: emit lossily rather than stall.
                continuation.yield(.token(String(decoding: pendingBytes, as: UTF8.self)))
                pendingBytes.removeAll(keepingCapacity: true)
            }

            let rc = withUnsafeMutablePointer(to: &token) { ptr in
                llama_decode(context, llama_batch_get_one(ptr, 1))
            }
            guard rc == 0 else { throw LanguageModelError.decodeFailed(rc) }
        }
        if !pendingBytes.isEmpty {
            continuation.yield(.token(String(decoding: pendingBytes, as: UTF8.self)))
        }

        let stats = GenerationStats(
            promptTokens: tokens.count,
            generatedTokens: generated,
            prefillSeconds: prefillSeconds,
            generationSeconds: Date().timeIntervalSince(genStart)
        )
        tokens.removeAll()
        continuation.yield(.finished(stats))
    }

    // MARK: - Helpers

    private func makeSampler(vocab: OpaquePointer, options: GenerationOptions) -> UnsafeMutablePointer<llama_sampler> {
        let chain = llama_sampler_chain_init(llama_sampler_chain_default_params())!
        if let grammar = options.grammar, let g = llama_sampler_init_grammar(vocab, grammar, "root") {
            llama_sampler_chain_add(chain, g)
        }
        llama_sampler_chain_add(chain, llama_sampler_init_penalties(llama_vocab_n_tokens(vocab), 64, options.repeatPenalty, 0, 0))
        llama_sampler_chain_add(chain, llama_sampler_init_top_k(options.topK))
        llama_sampler_chain_add(chain, llama_sampler_init_top_p(options.topP, 1))
        llama_sampler_chain_add(chain, llama_sampler_init_temp(options.temperature))
        llama_sampler_chain_add(chain, llama_sampler_init_dist(options.seed))
        return chain
    }

    private func tokenize(vocab: OpaquePointer, text: String) throws -> [llama_token] {
        let utf8Count = Int32(text.utf8.count)
        var capacity = utf8Count + 16
        var tokens = [llama_token](repeating: 0, count: Int(capacity))
        // The chat template already contains BOS/special tokens as text, so parse_special = true
        // and add_special = false (otherwise BOS would be doubled).
        var n = llama_tokenize(vocab, text, utf8Count, &tokens, capacity, false, true)
        if n < 0 {
            capacity = -n
            tokens = [llama_token](repeating: 0, count: Int(capacity))
            n = llama_tokenize(vocab, text, utf8Count, &tokens, capacity, false, true)
        }
        guard n >= 0 else { throw LanguageModelError.tokenizeFailed }
        return Array(tokens.prefix(Int(n)))
    }

    private func piece(vocab: OpaquePointer, token: llama_token) -> [UInt8] {
        var buffer = [CChar](repeating: 0, count: 64)
        var n = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, false)
        if n < 0 {
            buffer = [CChar](repeating: 0, count: Int(-n))
            n = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, false)
        }
        guard n > 0 else { return [] }
        return buffer.prefix(Int(n)).map { UInt8(bitPattern: $0) }
    }

    private func applyChatTemplate(model: OpaquePointer, messages: [ChatMessage]) throws -> String {
        let template = llama_model_chat_template(model, nil)
        guard let template else { return LlamaEngine.chatMLFallback(messages) }

        // C strings must outlive the call.
        let roles = messages.map { strdup($0.role.rawValue) }
        let contents = messages.map { strdup($0.content) }
        defer {
            roles.forEach { free($0) }
            contents.forEach { free($0) }
        }
        var chat = zip(roles, contents).map { llama_chat_message(role: UnsafePointer($0.0), content: UnsafePointer($0.1)) }

        let totalChars = messages.reduce(0) { $0 + $1.content.utf8.count }
        var buffer = [CChar](repeating: 0, count: max(1024, totalChars * 2 + 256))
        var n = llama_chat_apply_template(template, &chat, chat.count, true, &buffer, Int32(buffer.count))
        if n > Int32(buffer.count) {
            buffer = [CChar](repeating: 0, count: Int(n) + 1)
            n = llama_chat_apply_template(template, &chat, chat.count, true, &buffer, Int32(buffer.count))
        }
        guard n > 0 else {
            Log.warning("Chat template not supported by llama.cpp; using ChatML fallback", category: "ai")
            return LlamaEngine.chatMLFallback(messages)
        }
        let bytes = buffer.prefix(Int(n)).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// ChatML (what Qwen uses) — used when the GGUF has no usable template.
    static func chatMLFallback(_ messages: [ChatMessage]) -> String {
        var out = ""
        for m in messages {
            out += "<|im_start|>\(m.role.rawValue)\n\(m.content)<|im_end|>\n"
        }
        out += "<|im_start|>assistant\n"
        return out
    }
}
