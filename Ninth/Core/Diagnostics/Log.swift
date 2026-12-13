import Foundation
import os

/// One log line, kept in memory for the debug screen and bug reports.
struct LogEntry: Identifiable, Sendable, Hashable {
    enum Level: String, Sendable, CaseIterable {
        case debug, info, notice, warning, error

        var symbol: String {
            switch self {
            case .debug: "·"
            case .info: "i"
            case .notice: "•"
            case .warning: "!"
            case .error: "✕"
            }
        }
    }

    let id: UInt64
    let date: Date
    let level: Level
    let category: String
    let message: String

    var formatted: String {
        "\(LogEntry.timestampFormatter.string(from: date)) [\(level.rawValue.uppercased())] \(category): \(message)"
    }

    nonisolated(unsafe) static let timestampFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        f.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur")
        return f
    }()
}

/// In-memory ring buffer of recent log entries. Thread-safe.
final class LogRingBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [LogEntry] = []
    private var nextID: UInt64 = 0
    let capacity: Int

    init(capacity: Int) {
        precondition(capacity > 0)
        self.capacity = capacity
        storage.reserveCapacity(capacity)
    }

    @discardableResult
    func append(level: LogEntry.Level, category: String, message: String, date: Date = Date()) -> LogEntry {
        lock.lock(); defer { lock.unlock() }
        let entry = LogEntry(id: nextID, date: date, level: level, category: category, message: message)
        nextID &+= 1
        storage.append(entry)
        if storage.count > capacity {
            storage.removeFirst(storage.count - capacity)
        }
        return entry
    }

    func snapshot(last n: Int? = nil) -> [LogEntry] {
        lock.lock(); defer { lock.unlock() }
        guard let n, n < storage.count else { return storage }
        return Array(storage.suffix(n))
    }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        storage.removeAll(keepingCapacity: true)
    }
}

/// Appends log lines to Documents/Logs/ninth.log, rolling to ninth.1.log past `maxBytes`.
/// Documents is visible in the Files app ("On My iPhone › Ninth"), so Nines can grab logs.
final class FileLogSink: @unchecked Sendable {
    private let queue = DispatchQueue(label: "ninth.log.file", qos: .utility)
    let directory: URL
    let maxBytes: Int

    var currentFile: URL { directory.appendingPathComponent("ninth.log") }
    var rolledFile: URL { directory.appendingPathComponent("ninth.1.log") }

    init(directory: URL, maxBytes: Int = 1_000_000) {
        self.directory = directory
        self.maxBytes = maxBytes
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func write(_ line: String) {
        queue.async { [self] in
            let data = Data((line + "\n").utf8)
            let fm = FileManager.default
            if let size = (try? fm.attributesOfItem(atPath: currentFile.path)[.size] as? Int), size > maxBytes {
                try? fm.removeItem(at: rolledFile)
                try? fm.moveItem(at: currentFile, to: rolledFile)
            }
            if fm.fileExists(atPath: currentFile.path), let handle = try? FileHandle(forWritingTo: currentFile) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: currentFile, options: .atomic)
            }
        }
    }

    /// Blocks until queued writes are on disk (used before generating a bug report).
    func flush() {
        queue.sync {}
    }
}

/// App-wide logger: os.Logger (Console.app) + ring buffer (debug screen) + rolling file.
///
/// Usage: `Log.info("Loaded model", category: "ai")`
enum Log {
    static let subsystem = "com.ninesunit.ninth"
    static let buffer = LogRingBuffer(capacity: 2_000)
    static let file = FileLogSink(directory: Paths.logs)

    static func debug(_ message: String, category: String = "app") { log(.debug, message, category) }
    static func info(_ message: String, category: String = "app") { log(.info, message, category) }
    static func notice(_ message: String, category: String = "app") { log(.notice, message, category) }
    static func warning(_ message: String, category: String = "app") { log(.warning, message, category) }
    static func error(_ message: String, category: String = "app") { log(.error, message, category) }

    static func log(_ level: LogEntry.Level, _ message: String, _ category: String) {
        let entry = buffer.append(level: level, category: category, message: message)
        let logger = Logger(subsystem: subsystem, category: category)
        switch level {
        case .debug: logger.debug("\(message, privacy: .public)")
        case .info: logger.info("\(message, privacy: .public)")
        case .notice: logger.notice("\(message, privacy: .public)")
        case .warning: logger.warning("\(message, privacy: .public)")
        case .error: logger.error("\(message, privacy: .public)")
        }
        if level != .debug {
            file.write(entry.formatted)
        }
    }

    static var recentErrors: [LogEntry] {
        Array(buffer.snapshot().filter { $0.level == .error || $0.level == .warning }.suffix(20))
    }
}
