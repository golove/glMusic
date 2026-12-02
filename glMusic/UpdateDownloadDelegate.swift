import Foundation

// MARK: - Download Delegate

final class UpdateDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    var onProgress: ((Double, Int64, Int64) -> Void)?
    var onComplete: ((URL?, Error?) -> Void)?
    let fileExtension: String

    private var hasCompleted = false
    private let lock = NSLock()

    init(fileExtension: String = "zip") {
        self.fileExtension = fileExtension
        super.init()
    }

    private func notifyComplete(url: URL?, error: Error?) {
        lock.lock()
        defer { lock.unlock() }
        guard !hasCompleted else { return }
        hasCompleted = true
        onComplete?(url, error)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        if totalBytesExpectedToWrite > 0 {
            let progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            onProgress?(progress, totalBytesWritten, totalBytesExpectedToWrite)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // 1. 校验 HTTP 状态码
        if let httpResponse = downloadTask.response as? HTTPURLResponse,
           !(200...299).contains(httpResponse.statusCode) {
            let statusCode = httpResponse.statusCode
            let desc = statusCode == 504
                ? "下载服务器连接超时 (504)，请重试".localized
                : String(format: "服务器响应错误 (HTTP %d)".localized, statusCode)
            let error = NSError(domain: "UpdateManager", code: statusCode, userInfo: [NSLocalizedDescriptionKey: desc])
            notifyComplete(url: nil, error: error)
            return
        }

        // 2. 校验文件大小及是否为 HTML 错误页面
        let fileSize = (try? FileManager.default.attributesOfItem(atPath: location.path)[.size] as? Int64) ?? 0
        if fileSize < 50_000 {
            let isHtml = (try? String(contentsOf: location, encoding: .utf8))?.contains("<html") ?? false
            let desc = isHtml ? "下载服务器网关超时或网络异常，请重试".localized : "下载文件损坏或不完整".localized
            let error = NSError(domain: "UpdateManager", code: -1001, userInfo: [NSLocalizedDescriptionKey: desc])
            notifyComplete(url: nil, error: error)
            return
        }

        // 3. 移动到临时文件，保留实际格式后缀
        let ext = fileExtension.isEmpty ? "zip" : fileExtension
        let tempName = "update_\(UUID().uuidString).\(ext)"
        let tempFile = FileManager.default.temporaryDirectory.appendingPathComponent(tempName)
        do {
            try FileManager.default.moveItem(at: location, to: tempFile)
            notifyComplete(url: tempFile, error: nil)
        } catch {
            notifyComplete(url: nil, error: error)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            notifyComplete(url: nil, error: error)
        }
    }
}
