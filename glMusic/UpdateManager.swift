//
//  UpdateManager.swift
//  glMusic
//
//  Created by go love on 11/8/26.
//

import SwiftUI
import Foundation
import AppKit

// MARK: - Models

struct GitHubRelease: Codable, Identifiable {
    var id: String { tagName }
    let tagName: String
    let name: String?
    let body: String?
    let htmlUrl: String
    let publishedAt: String?
    let assets: [GitHubAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlUrl = "html_url"
        case publishedAt = "published_at"
        case assets
    }

    var versionString: String {
        tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
    }

    var zipAsset: GitHubAsset? {
        assets.first { $0.name.lowercased().hasSuffix(".zip") }
    }

    var dmgAsset: GitHubAsset? {
        assets.first { $0.name.lowercased().hasSuffix(".dmg") }
    }
}

struct GitHubAsset: Codable {
    let id: Int?
    let name: String
    let size: Int
    let url: String?
    let browserDownloadUrl: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case size
        case url
        case browserDownloadUrl = "browser_download_url"
    }
}

// MARK: - Update Manager

@MainActor
@Observable
final class UpdateManager {
    static let shared = UpdateManager()

    var isChecking: Bool = false
    var showUpdateDialog: Bool = false
    var latestRelease: GitHubRelease?

    var isDownloading: Bool = false
    var downloadProgress: Double = 0.0
    var downloadedBytes: Int64 = 0
    var totalBytes: Int64 = 0
    var statusMessage: String = ""
    var errorMessage: String?

    // 手动检查时若已是最新版本弹出的提示
    var showUpToDateAlert: Bool = false

    private let repoOwner = "golove"
    private let repoName = "glMusic"
    private var downloadTask: URLSessionDownloadTask?
    private var downloadDelegate: UpdateDownloadDelegate?

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    private init() {}

    /// 检查 GitHub Releases 是否有新版本
    /// - Parameter isUserInitiated: 是否为用户主动点击（手动检查）。后台检查时会节流以避免消耗 GitHub 配额。
    func checkForUpdates(isUserInitiated: Bool = false) async {
        guard !isChecking else { return }

        // 非用户主动发起的检查，控制 4 小时间隔
        if !isUserInitiated {
            let lastCheck = UserDefaults.standard.object(forKey: "last_update_check_time") as? Date ?? .distantPast
            if Date().timeIntervalSince(lastCheck) < 4 * 3600 {
                return
            }
        }

        isChecking = true
        errorMessage = nil

        do {
            let apiURL = URL(string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest")!
            var request = URLRequest(url: apiURL)
            request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
            request.setValue("glMusic/\(currentVersion)", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 10

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
                if isUserInitiated {
                    errorMessage = "检查更新失败，请稍后重试".localized
                }
                isChecking = false
                return
            }

            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            UserDefaults.standard.set(Date(), forKey: "last_update_check_time")

            let newVer = release.versionString
            let curVer = currentVersion

            if Self.isVersion(newVer, greaterThan: curVer) {
                self.latestRelease = release
                self.showUpdateDialog = true
            } else if isUserInitiated {
                self.showUpToDateAlert = true
            }
        } catch {
            print("检查更新异常: \(error)")
            if isUserInitiated {
                self.errorMessage = String(format: "%@: %@", "检查更新失败".localized, error.localizedDescription)
            }
        }

        isChecking = false
    }

    /// 开始下载并自动替换重启
    func startDownloadAndInstall(useFallbackBrowserUrl: Bool = false) {
        guard let release = latestRelease, let asset = release.zipAsset ?? release.dmgAsset else {
            errorMessage = "未找到可供安装的更新文件".localized
            return
        }

        let isZip = asset.name.lowercased().hasSuffix(".zip")
        let isDmg = asset.name.lowercased().hasSuffix(".dmg")
        let fileExt = isZip ? "zip" : (isDmg ? "dmg" : (URL(string: asset.name)?.pathExtension ?? "zip"))

        var request: URLRequest
        if !useFallbackBrowserUrl, let assetUrlString = asset.url, let assetApiUrl = URL(string: assetUrlString) {
            request = URLRequest(url: assetApiUrl)
            request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        } else if !useFallbackBrowserUrl,
                  let assetId = asset.id,
                  let assetApiUrl = URL(
                      string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/assets/\(assetId)"
                  ) {
            request = URLRequest(url: assetApiUrl)
            request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        } else if let browserUrl = URL(string: asset.browserDownloadUrl) {
            request = URLRequest(url: browserUrl)
        } else {
            errorMessage = "下载地址无效".localized
            return
        }

        request.setValue("glMusic/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 120

        isDownloading = true
        downloadProgress = 0.0
        downloadedBytes = 0
        totalBytes = Int64(asset.size)
        statusMessage = "正在连接下载服务器...".localized
        errorMessage = nil

        let delegate = UpdateDownloadDelegate(fileExtension: fileExt)
        self.downloadDelegate = delegate

        delegate.onProgress = { [weak self] progress, current, total in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.downloadProgress = progress
                self.downloadedBytes = current
                self.totalBytes = total
                self.statusMessage = String(
                    format: "%@ (%@ / %@)".localized,
                    "正在下载更新包".localized,
                    self.formatBytes(current),
                    self.formatBytes(total)
                )
            }
        }

        delegate.onComplete = { [weak self] localURL, error in
            Task { @MainActor [weak self] in
                guard let self = self else { return }

                if let error = error {
                    // 如果使用 API 路线失败，且尚未尝试过浏览器直链，自动降级尝试浏览器路线
                    if !useFallbackBrowserUrl, URL(string: asset.browserDownloadUrl) != nil {
                        print("API 资产下载失败 (\(error.localizedDescription))，自动尝试备用下载路线...")
                        self.startDownloadAndInstall(useFallbackBrowserUrl: true)
                        return
                    }

                    self.isDownloading = false
                    self.errorMessage = String(format: "%@: %@", "下载更新失败".localized, error.localizedDescription)
                    return
                }

                guard let localURL = localURL else {
                    self.isDownloading = false
                    self.errorMessage = "下载文件为空".localized
                    return
                }

                self.statusMessage = "正在解压并准备安装...".localized

                Task.detached(priority: .userInitiated) {
                    await self.processAndRelaunch(downloadedFile: localURL, isZip: isZip)
                }
            }
        }

        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        let task = session.downloadTask(with: request)
        self.downloadTask = task
        task.resume()
    }

    /// 取消下载
    func cancelDownload() {
        downloadTask?.cancel()
        downloadTask = nil
        isDownloading = false
        statusMessage = ""
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    /// 比较两个语义化版本号，若 v1 > v2 则返回 true
    static func isVersion(_ version1: String, greaterThan version2: String) -> Bool {
        let parts1 = version1.split(separator: ".").compactMap { Int($0) }
        let parts2 = version2.split(separator: ".").compactMap { Int($0) }
        let maxCount = max(parts1.count, parts2.count)
        for index in 0..<maxCount {
            let num1 = index < parts1.count ? parts1[index] : 0
            let num2 = index < parts2.count ? parts2[index] : 0
            if num1 > num2 { return true }
            if num1 < num2 { return false }
        }
        return false
    }
}

