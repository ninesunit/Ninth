import Foundation
import CryptoKit

enum FileHasher {
    /// Streams the file through SHA256 in 8 MB chunks (models are ~1 GB, so never load whole).
    static func sha256(of url: URL, progress: (@Sendable (Double) -> Void)? = nil) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let total = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
        var hasher = SHA256()
        var read: Int64 = 0
        let chunk = 8 * 1024 * 1024
        while true {
            let data = try autoreleasepool { try handle.read(upToCount: chunk) } ?? Data()
            if data.isEmpty { break }
            hasher.update(data: data)
            read += Int64(data.count)
            if total > 0 { progress?(Double(read) / Double(total)) }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
