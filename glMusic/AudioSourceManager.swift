//
//  AudioSourceManager.swift
//  glMusic
//
//  Created by go love on 12/14/26.
//

import Foundation
import SwiftUI
import os
@preconcurrency import NeteaseCloudMusicAPI

nonisolated enum AudioSourceError: LocalizedError, Equatable {
    case invalidURL
    case emptyScript
    case unreadableFile
    case scriptDownloadFailed
    case manifestDownloadFailed
    case invalidManifest

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "请输入有效的 http 或 https 服务地址".localized
        case .emptyScript:
            return "脚本内容为空，无法导入".localized
        case .unreadableFile:
            return "无法读取所选脚本文件".localized
        case .scriptDownloadFailed:
            return "脚本下载失败，请检查地址或网络".localized
        case .manifestDownloadFailed:
            return "订阅清单下载失败，请检查地址或网络".localized
        case .invalidManifest:
            return "订阅清单格式无效或不包含可用音源".localized
        }
    }
}

/// 持久化音源配置模型（值类型 + 求和类型，消除非法状态组合）
nonisolated struct UnblockSourceConfig: Identifiable, Codable, Equatable, Sendable {
    enum SourceKind: Codable, Equatable, Sendable {
        case builtInGD
        case builtInOIAPI
        case serverMatch(name: String, serverUrl: String)
        case serverNcmget(name: String, serverUrl: String)
        case customHTTP(name: String, baseURL: String, urlTemplate: String?)
        case jsScript(name: String, script: String)
    }

    let id: UUID
    var isEnabled: Bool
    var kind: SourceKind
    var subscriptionId: UUID? = nil

    init(id: UUID, isEnabled: Bool, kind: SourceKind, subscriptionId: UUID? = nil) {
        self.id = id
        self.isEnabled = isEnabled
        self.kind = kind
        self.subscriptionId = subscriptionId
    }

    static let builtInGDId = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    static let builtInGD = UnblockSourceConfig(id: builtInGDId, isEnabled: true, kind: .builtInGD)
    static let builtInQLMId = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    static let builtInQLM = UnblockSourceConfig(
        id: builtInQLMId,
        isEnabled: true,
        kind: .serverMatch(name: "本地解灰", serverUrl: "http://127.0.0.1:3000")
    )
    static let builtInOIAPIId = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
    static let builtInOIAPI = UnblockSourceConfig(id: builtInOIAPIId, isEnabled: true, kind: .builtInOIAPI)

    var isBuiltIn: Bool {
        switch kind {
        case .builtInGD, .builtInOIAPI: return true
        default: return false
        }
    }

    var isFromSubscription: Bool {
        subscriptionId != nil
    }

    /// 用于订阅刷新合并时保持用户原有开关状态
    var subscriptionDedupeKey: String {
        switch kind {
        case .builtInGD: return "builtin:gd"
        case .builtInOIAPI: return "builtin:oiapi"
        case .serverMatch(let name, let url): return "match:\(name)|\(url)"
        case .serverNcmget(let name, let url): return "ncmget:\(name)|\(url)"
        case .customHTTP(let name, let url, let tpl): return "http:\(name)|\(url)|\(tpl ?? "")"
        case .jsScript(let name, _): return "js:\(name)"
        }
    }

    var probeURL: URL? {
        switch kind {
        case .builtInGD:
            return URL(string: ServerUnblockSource.gdDefaultURL)
        case .builtInOIAPI:
            return URL(string: OIAPIUnblockSource.endpointURL)
        case .serverMatch(_, let serverUrl), .serverNcmget(_, let serverUrl):
            return URL(string: serverUrl)
        case .customHTTP(_, let baseURL, _):
            return URL(string: baseURL)
        case .jsScript:
            return nil
        }
    }

    var probeTimeoutSeconds: TimeInterval {
        if let urlStr = probeURL?.absoluteString, AudioSourceManager.isLoopback(urlStr) {
            return 0.5
        }
        return 3.0
    }

    var matchTimeoutSeconds: TimeInterval {
        switch kind {
        case .jsScript:
            return 15.0
        case .builtInOIAPI:
            return 12.0
        case .builtInGD, .serverMatch, .serverNcmget, .customHTTP:
            // 本地解灰服务未启动时会立刻 connection refused；运行中仍需向上游多平台检索，不能设得太短
            return 10.0
        }
    }

    @MainActor var displayName: String {
        switch kind {
        case .builtInGD:
            return "GD音乐台".localized
        case .builtInOIAPI:
            return "OIAPI 酷我".localized
        case .serverMatch(let name, _),
             .serverNcmget(let name, _),
             .customHTTP(let name, _, _),
             .jsScript(let name, _):
            return name
        }
    }

    @MainActor var typeBadge: String {
        switch kind {
        case .builtInGD, .builtInOIAPI:
            return "内置".localized
        case .serverMatch, .serverNcmget:
            return "后端".localized
        case .customHTTP:
            return "HTTP"
        case .jsScript:
            return "JS"
        }
    }

    @MainActor var detailDescription: String {
        switch kind {
        case .builtInGD:
            return ServerUnblockSource.gdDefaultURL
        case .builtInOIAPI:
            return OIAPIUnblockSource.endpointURL
        case .serverMatch(_, let serverUrl):
            return "\(serverUrl) (/song/url/match)"
        case .serverNcmget(_, let serverUrl):
            return "\(serverUrl) (/song/url/ncmget)"
        case .customHTTP(_, let baseURL, let urlTemplate):
            if let urlTemplate, !urlTemplate.isEmpty {
                return urlTemplate
            }
            return baseURL
        case .jsScript(_, let script):
            let isLx = script.contains("globalThis.lx") || script.contains("EVENT_NAMES")
            return isLx
                ? "洛雪插件格式 (%d 字符)".localized(with: script.count)
                : "通用 JS 脚本 (%d 字符)".localized(with: script.count)
        }
    }

    nonisolated func makeSDKSource() -> NCMUnblockSource {
        switch kind {
        case .builtInGD:
            return ServerUnblockSource.gd(name: "GD音乐台")
        case .builtInOIAPI:
            return OIAPIUnblockSource()
        case .serverMatch(let name, let serverUrl):
            return ServerUnblockSource(name: name, serverUrl: serverUrl, mode: .match)
        case .serverNcmget(let name, let serverUrl):
            return ServerUnblockSource(name: name, serverUrl: serverUrl, mode: .ncmget)
        case .customHTTP(let name, let baseURL, let urlTemplate):
            return CustomURLSource(name: name, baseURL: baseURL, urlTemplate: urlTemplate)
        case .jsScript(let name, let script):
            return JSScriptSource(name: name, script: script)
        }
    }
}

/// 音源配置与优先级管理器
@MainActor
@Observable
final class AudioSourceManager {
    static let shared = AudioSourceManager()
    nonisolated static let autoUnblockDefaultsKey = "audio_auto_unblock_enabled"

    var autoUnblockEnabled: Bool {
        didSet {
            guard !isApplyingLoadedState else { return }
            defaults.set(autoUnblockEnabled, forKey: Self.autoUnblockDefaultsKey)
            syncIfNeeded()
        }
    }

    var sources: [UnblockSourceConfig] {
        didSet {
            guard !isApplyingLoadedState else { return }
            persistSources()
            syncIfNeeded()
        }
    }

    var subscriptions: [AudioSourceSubscription] {
        didSet {
            guard !isApplyingLoadedState else { return }
            persistSubscriptions()
        }
    }

    @ObservationIgnored private let storageFileURL: URL
    @ObservationIgnored private let subscriptionsFileURL: URL
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let syncToNetwork: Bool
    @ObservationIgnored private var isApplyingLoadedState = false

    private convenience init() {
        self.init(
            storageFileURL: AppPaths.appSupportFile("audio_sources.json"),
            subscriptionsFileURL: AppPaths.appSupportFile("audio_source_subscriptions.json"),
            defaults: .standard,
            syncToNetwork: !AppPaths.isPreview && !AppPaths.isRunningTests
        )
    }

    init(
        storageFileURL: URL,
        subscriptionsFileURL: URL? = nil,
        defaults: UserDefaults = .standard,
        syncToNetwork: Bool = false
    ) {
        self.storageFileURL = storageFileURL
        self.subscriptionsFileURL = subscriptionsFileURL ?? storageFileURL
            .deletingLastPathComponent()
            .appendingPathComponent("audio_source_subscriptions.json")
        self.defaults = defaults
        self.syncToNetwork = syncToNetwork
        self.isApplyingLoadedState = true
        let isDefaultStore = (storageFileURL == AppPaths.appSupportFile("audio_sources.json"))
        self.autoUnblockEnabled = Self.loadAutoUnblockEnabled(from: defaults)
        if syncToNetwork, isDefaultStore,
           let bootstrap = NetworkManager.shared.consumeInitialAudioSourceConfigs() {
            self.sources = bootstrap
        } else {
            self.sources = Self.loadConfigsSync(from: storageFileURL)
        }
        self.subscriptions = Self.loadSubscriptionsSync(from: self.subscriptionsFileURL)
        self.isApplyingLoadedState = false
        if !(syncToNetwork && isDefaultStore) {
            syncIfNeeded()
        }
        if syncToNetwork {
            Task { await self.repairMisconfiguredScriptSources() }
        }
    }

    // MARK: - Boundary Load & Save

    @ObservationIgnored nonisolated static let persistenceQueue = DispatchQueue(label: "com.glmusic.audioSources.persistence", qos: .utility)

    nonisolated static let sharedEphemeralSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    nonisolated static func loadAutoUnblockEnabled(from defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: autoUnblockDefaultsKey) == nil {
            return true
        }
        return defaults.bool(forKey: autoUnblockDefaultsKey)
    }

    nonisolated static func loadConfigsSync(from fileURL: URL) -> [UnblockSourceConfig] {
        if AppPaths.isRunningTests {
            persistenceQueue.sync {}
        }
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([UnblockSourceConfig].self, from: data),
              !decoded.isEmpty else {
            return [.builtInQLM, .builtInOIAPI, .builtInGD]
        }
        // 内置源原地刷新为当前地址（旧配置里存的公共接口已失效），保留用户排序与启用状态
        var refreshed = decoded
        if let idx = refreshed.firstIndex(where: { $0.id == UnblockSourceConfig.builtInQLMId }) {
            refreshed[idx].kind = UnblockSourceConfig.builtInQLM.kind
        } else {
            refreshed.insert(.builtInQLM, at: 0)
        }
        // 老配置迁移：自动补入内置 OIAPI 酷我源，插在 GD 兜底源之前（不打乱已有置顶自定义源）
        if !refreshed.contains(where: { $0.id == UnblockSourceConfig.builtInOIAPIId }) {
            if let gdIdx = refreshed.firstIndex(where: { $0.id == UnblockSourceConfig.builtInGDId }) {
                refreshed.insert(.builtInOIAPI, at: gdIdx)
            } else {
                refreshed.append(.builtInOIAPI)
            }
        }
        return refreshed
    }

    nonisolated static func loadSubscriptionsSync(from fileURL: URL) -> [AudioSourceSubscription] {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([AudioSourceSubscription].self, from: data) else {
            return []
        }
        return decoded
    }

    nonisolated static func buildSDKManager(
        from configs: [UnblockSourceConfig],
        tracker: AudioSourceHealthTracker = .shared
    ) -> UnblockManager {
        let manager = UnblockManager()
        for config in configs where config.isEnabled {
            let resilient = ResilientUnblockSource(
                sourceId: config.id,
                inner: config.makeSDKSource(),
                tracker: tracker,
                timeoutSeconds: config.matchTimeoutSeconds
            )
            manager.register(resilient)
        }
        return manager
    }

    nonisolated static func normalizedHTTPURL(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            throw AudioSourceError.invalidURL
        }
        let withoutTrailingSlash = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        return withoutTrailingSlash
    }

    // MARK: - Remote JS Script

    /// 地址路径以 .js 结尾即视为脚本文件（如洛雪插件 CDN 链接），而不是 HTTP 解析接口
    nonisolated static func isScriptURL(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return URL(string: trimmed)?.pathExtension.lowercased() == "js"
    }

    nonisolated static func downloadScript(from url: URL) async throws -> String {
        guard let (data, response) = try? await sharedEphemeralSession.data(from: url),
              (response as? HTTPURLResponse)?.statusCode ?? 200 == 200,
              data.count <= maxRemoteScriptBytes,
              let content = String(data: data, encoding: .utf8) else {
            throw AudioSourceError.scriptDownloadFailed
        }
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AudioSourceError.emptyScript
        }
        return content
    }

    /// 把误存为 customHTTP 的 .js 地址替换为 JS 脚本源，保留 id / 启用状态 / 优先级；下载失败的条目原样保留
    nonisolated static func repairedConfigs(
        _ configs: [UnblockSourceConfig],
        fetch: @Sendable @escaping (URL) async throws -> String
    ) async -> [UnblockSourceConfig] {
        let targets: [(index: Int, name: String, url: URL)] = configs.enumerated().compactMap { index, config in
            guard case .customHTTP(let name, let baseURL, let template) = config.kind,
                  template == nil, isScriptURL(baseURL),
                  let url = URL(string: baseURL) else { return nil }
            return (index, name, url)
        }
        guard !targets.isEmpty else { return configs }

        var result = configs
        await withTaskGroup(of: (Int, String, String)?.self) { group in
            for target in targets {
                group.addTask {
                    guard let script = try? await fetch(target.url) else { return nil }
                    return (target.index, target.name, script)
                }
            }
            for await fetched in group {
                if let (index, name, script) = fetched {
                    result[index].kind = .jsScript(name: name, script: script)
                }
            }
        }
        return result
    }

    private func repairMisconfiguredScriptSources() async {
        let snapshot = sources
        let repaired = await Self.repairedConfigs(snapshot, fetch: { try await Self.downloadScript(from: $0) })
        guard repaired != snapshot, sources == snapshot else { return }
        AppLogger.storage.info("已将 .js 地址的自定义 HTTP 音源修正为 JS 脚本音源")
        sources = repaired
    }

    // MARK: - Mutations

    /// 从远程 .js 地址下载并导入 JS 音源；name 为空时使用脚本内 @name
    @discardableResult
    func addJSScript(fromRemote urlString: String, name: String) async throws -> UnblockSourceConfig {
        let validURL = try Self.normalizedHTTPURL(urlString)
        guard let url = URL(string: validURL) else { throw AudioSourceError.invalidURL }
        let content = try await Self.downloadScript(from: url)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackName = url.deletingPathExtension().lastPathComponent
        let resolvedName = trimmedName.isEmpty
            ? JSScriptSource(name: fallbackName.isEmpty ? "JS音源" : fallbackName, script: content).name
            : trimmedName
        let config = UnblockSourceConfig(
            id: UUID(),
            isEnabled: true,
            kind: .jsScript(name: resolvedName, script: content)
        )
        sources.insert(config, at: 0)
        return config
    }

    @discardableResult
    func addJSScript(from fileURL: URL) async throws -> UnblockSourceConfig {
        let fallbackName = fileURL.deletingPathExtension().lastPathComponent
        let (resolvedName, scriptContent): (String, String) = try await Task.detached(priority: .userInitiated) {
            let needsSecurityScope = fileURL.startAccessingSecurityScopedResource()
            defer {
                if needsSecurityScope { fileURL.stopAccessingSecurityScopedResource() }
            }
            guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
                throw AudioSourceError.unreadableFile
            }
            guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw AudioSourceError.emptyScript
            }
            let probe = JSScriptSource(name: fallbackName.isEmpty ? "JS音源" : fallbackName, script: content)
            return (probe.name, content)
        }.value

        let config = UnblockSourceConfig(
            id: UUID(),
            isEnabled: true,
            kind: .jsScript(name: resolvedName, script: scriptContent)
        )
        // 用户新增的自定义脚本优先排在内置源之前，便于立即生效
        sources.insert(config, at: 0)
        return config
    }

    @discardableResult
    func addCustomHTTP(name: String, baseURL: String, urlTemplate: String? = nil) throws -> UnblockSourceConfig {
        let validBase = try Self.normalizedHTTPURL(baseURL)
        let trimmedTemplate = urlTemplate?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTemplate = (trimmedTemplate?.isEmpty == false) ? trimmedTemplate : nil
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmedName.isEmpty ? "自定义音源".localized : trimmedName

        let config = UnblockSourceConfig(
            id: UUID(),
            isEnabled: true,
            kind: .customHTTP(name: resolvedName, baseURL: validBase, urlTemplate: cleanTemplate)
        )
        sources.insert(config, at: 0)
        return config
    }

    @discardableResult
    func addServerBackend(name: String, serverUrl: String, mode: ServerUnblockSource.Mode) throws -> UnblockSourceConfig {
        let validURL = try Self.normalizedHTTPURL(serverUrl)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let config: UnblockSourceConfig
        switch mode {
        case .match:
            let resolvedName = trimmedName.isEmpty ? "后端解灰 (match)" : trimmedName
            config = UnblockSourceConfig(id: UUID(), isEnabled: true, kind: .serverMatch(name: resolvedName, serverUrl: validURL))
        case .ncmget:
            let resolvedName = trimmedName.isEmpty ? "后端解灰 (GD)" : trimmedName
            config = UnblockSourceConfig(id: UUID(), isEnabled: true, kind: .serverNcmget(name: resolvedName, serverUrl: validURL))
        case .gdDirect:
            config = .builtInGD
        }
        if config.isBuiltIn {
            if !sources.contains(where: \.isBuiltIn) {
                sources.append(config)
            }
        } else {
            sources.insert(config, at: 0)
        }
        return config
    }

    func toggleSource(id: UUID) {
        guard let idx = sources.firstIndex(where: { $0.id == id }) else { return }
        sources[idx].isEnabled.toggle()
    }

    func moveSources(fromOffsets: IndexSet, toOffset: Int) {
        sources.move(fromOffsets: fromOffsets, toOffset: toOffset)
    }

    func removeSource(id: UUID) {
        sources.removeAll { $0.id == id && !$0.isBuiltIn }
    }

    func resetToDefault() {
        autoUnblockEnabled = true
        sources = [.builtInQLM, .builtInOIAPI, .builtInGD]
    }

    // MARK: - Persistence & Network Sync

    private func persistSources() {
        let snapshot = sources
        let targetURL = storageFileURL
        Self.persistenceQueue.async {
            do {
                let data = try JSONEncoder().encode(snapshot)
                try FileManager.default.createDirectory(
                    at: targetURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try data.write(to: targetURL, options: .atomic)
            } catch {
                AppLogger.storage.error("保存音源配置失败: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func persistSubscriptions() {
        let snapshot = subscriptions
        let targetURL = subscriptionsFileURL
        Self.persistenceQueue.async {
            do {
                let data = try JSONEncoder().encode(snapshot)
                try FileManager.default.createDirectory(
                    at: targetURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try data.write(to: targetURL, options: .atomic)
            } catch {
                AppLogger.storage.error("保存音源订阅失败: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func syncIfNeeded() {
        guard syncToNetwork else { return }
        let enabled = autoUnblockEnabled
        let configs = sources
        Task.detached(priority: .userInitiated) {
            let sdkManager = AudioSourceManager.buildSDKManager(from: configs)
            await MainActor.run {
                NetworkManager.shared.applyUnblockConfiguration(enabled: enabled, manager: sdkManager)
            }
        }
    }
}
