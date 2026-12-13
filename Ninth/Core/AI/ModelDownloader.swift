import Foundation

/// Downloads a GGUF into Application Support/Models and verifies its SHA256.
///
/// Verification order:
/// 1. The pinned hash in `ModelSpec.sha256`, if set.
/// 2. Otherwise the hash Hugging Face sends for LFS files (`X-Linked-Etag`),
///    captured from the redirect during the download.
/// 3. If neither is available the file is kept but marked "unverified" in the log.
final class ModelDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    struct Progress: Sendable {
        var receivedBytes: Int64
        var expectedBytes: Int64
        var fraction: Double { expectedBytes > 0 ? Double(receivedBytes) / Double(expectedBytes) : 0 }
    }

    enum DownloadError: LocalizedError {
        case httpStatus(Int)
        case hashMismatch(expected: String, actual: String)
        case moveFailed(String)

        var errorDescription: String? {
            switch self {
            case .httpStatus(let code): "Download failed (HTTP \(code))."
            case .hashMismatch(let expected, let actual):
                "Downloaded file is corrupted (SHA256 \(actual.prefix(12))… ≠ expected \(expected.prefix(12))…). Deleted it — try again."
            case .moveFailed(let why): "Couldn't save the model: \(why)"
            }
        }
    }

    struct Result: Sendable {
        var url: URL
        var sha256: String
        var verified: Bool
    }

    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?
    private var progressHandler: (@Sendable (Progress) -> Void)?
    private var linkedHash: String?
    private var destination: URL?
    private var session: URLSession?
    private var task: URLSessionDownloadTask?

    func download(
        _ spec: ModelSpec,
        progress: @escaping @Sendable (Progress) -> Void,
        hashing: @escaping @Sendable (Double) -> Void
    ) async throws -> Result {
        let partial = Paths.models.appendingPathComponent(spec.fileName + ".part")
        let fileURL = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<URL, Error>) in
                lock.lock()
                continuation = cont
                progressHandler = progress
                linkedHash = nil
                destination = partial
                let config = URLSessionConfiguration.default
                config.timeoutIntervalForRequest = 60
                config.timeoutIntervalForResource = 60 * 60 * 3
                config.waitsForConnectivity = true
                let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
                self.session = session
                let task = session.downloadTask(with: spec.downloadURL)
                self.task = task
                lock.unlock()
                task.resume()
            }
        } onCancel: {
            self.cancel()
        }

        Log.info("Download finished, verifying SHA256…", category: "model")
        let actual = try FileHasher.sha256(of: fileURL, progress: hashing)
        let expected = spec.sha256?.lowercased() ?? lockedLinkedHash()
        if let expected, expected != actual {
            try? FileManager.default.removeItem(at: fileURL)
            throw DownloadError.hashMismatch(expected: expected, actual: actual)
        }
        if expected == nil {
            Log.warning("No reference SHA256 for \(spec.fileName); kept unverified (sha256 \(actual))", category: "model")
        }

        let final = spec.localURL
        do {
            try? FileManager.default.removeItem(at: final)
            try FileManager.default.moveItem(at: fileURL, to: final)
        } catch {
            throw DownloadError.moveFailed(error.localizedDescription)
        }
        Log.notice("Model saved: \(spec.fileName) sha256=\(actual) verified=\(expected != nil)", category: "model")
        return Result(url: final, sha256: actual, verified: expected != nil)
    }

    func cancel() {
        lock.lock()
        let task = self.task
        lock.unlock()
        task?.cancel()
    }

    private func lockedLinkedHash() -> String? {
        lock.lock(); defer { lock.unlock() }
        return linkedHash
    }

    private func finish(_ result: Swift.Result<URL, Error>) {
        lock.lock()
        let cont = continuation
        continuation = nil
        session?.finishTasksAndInvalidate()
        session = nil
        task = nil
        lock.unlock()
        cont?.resume(with: result)
    }

    // MARK: URLSessionDownloadDelegate

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        // Hugging Face puts the LFS SHA256 on the redirect from /resolve/ to the CDN.
        if let hash = ModelCatalog.sha256(fromETag: response.value(forHTTPHeaderField: "X-Linked-Etag")) {
            lock.lock(); linkedHash = hash; lock.unlock()
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        lock.lock(); let handler = progressHandler; lock.unlock()
        handler?(Progress(receivedBytes: totalBytesWritten, expectedBytes: totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // Must move the file before returning: iOS deletes `location` afterwards.
        if let http = downloadTask.response as? HTTPURLResponse {
            if !(200..<300).contains(http.statusCode) {
                finish(.failure(DownloadError.httpStatus(http.statusCode)))
                return
            }
            lock.lock()
            if linkedHash == nil {
                // Only X-Linked-Etag is trusted: a CDN's own ETag is not the file's SHA256.
                linkedHash = ModelCatalog.sha256(fromETag: http.value(forHTTPHeaderField: "X-Linked-Etag"))
            }
            lock.unlock()
        }
        lock.lock(); let dest = destination; lock.unlock()
        guard let dest else { return }
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: location, to: dest)
            finish(.success(dest))
        } catch {
            finish(.failure(DownloadError.moveFailed(error.localizedDescription)))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            finish(.failure(error))
        }
    }
}
