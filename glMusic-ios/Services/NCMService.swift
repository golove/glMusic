//
//  NCMService.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import AVFoundation
import Foundation
@preconcurrency import NeteaseCloudMusicAPI
import Observation

// MARK: - Playback Resolution & Account Models

struct SongPlayInfo: Equatable, Sendable {
    let url: URL
    let isUnblocked: Bool
    let sourcePlatform: String?
    let isFreeTrial: Bool
    let freeTrialSeconds: Int?
}

struct AccountProfile: Equatable, Sendable {
    let userId: Int
    let nickname: String
    let avatarUrlString: String
    let vipType: Int

    var isVIP: Bool { vipType > 0 }
    var avatarURL: URL? { NCMFormatters.thumbnailURL(from: avatarUrlString, width: 200) }
}

enum QRLoginStatus: Equatable, Sendable {
    case expired
    case waitingForScan
    case waitingForConfirm(nickname: String?)
    case succeeded
}

struct CustomUnblockSourceConfig: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var baseURL: String
    var urlTemplate: String?
    var isEnabled: Bool = true
}

struct JSScriptSourceConfig: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var script: String
    var isEnabled: Bool = true
    var isLxFormat: Bool = false
}

struct UnblockDiagnosticItem: Identifiable, Hashable, Sendable {
    let id = UUID()
    let sourceName: String
    let platformKey: String
    let success: Bool
    let detail: String
    let url: String
}

// MARK: - NCMService

@MainActor
@Observable
final class NCMService {
    private static let qualityStorageKey = "ncm_preferred_sound_quality"
    private static let serverUrlStorageKey = "ncm_backend_server_url"
    private static let autoUnblockStorageKey = "ncm_auto_unblock_enabled"
    private static let qlmSourceStorageKey = "ncm_qlm_unblock_enabled"
    private static let smartKuwoStorageKey = "ncm_smart_kuwo_unblock_enabled"
    private static let gdSourceStorageKey = "ncm_gd_unblock_enabled"
    private static let customSourcesStorageKey = "ncm_custom_unblock_sources"
    private static let jsSourcesStorageKey = "ncm_js_unblock_sources"
    private static let authCookieKeychainKey = "ncm_auth_cookie"
    static let builtInQLMServerURL = "https://api.qlm.org.cn"

    private(set) var client: NCMClient
    private(set) var accountProfile: AccountProfile?
    private(set) var customURLSources: [CustomUnblockSourceConfig] = []
    private(set) var jsScriptSources: [JSScriptSourceConfig] = []

    private var sessionInitialized = false
    private var sessionTask: Task<Void, Never>?
    private var resolvedUnblockCache: [String: (info: SongPlayInfo, cachedAt: Date)] = [:]
    private let unblockCacheTTL: TimeInterval = 300

    var isLoggedIn: Bool {
        accountProfile != nil || client.currentCookies["MUSIC_U"] != nil
    }

    var serverUrl: String {
        didSet {
            let trimmed = serverUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.set(trimmed, forKey: Self.serverUrlStorageKey)
            client.serverUrl = trimmed.isEmpty ? nil : trimmed
            rebuildUnblockConfiguration()
        }
    }

    var preferredQuality: SoundQualityType {
        didSet {
            UserDefaults.standard.set(preferredQuality.rawValue, forKey: Self.qualityStorageKey)
        }
    }

    var isAutoUnblockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isAutoUnblockEnabled, forKey: Self.autoUnblockStorageKey)
            rebuildUnblockConfiguration()
        }
    }

    var isQLMSourceEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isQLMSourceEnabled, forKey: Self.qlmSourceStorageKey)
            rebuildUnblockConfiguration()
        }
    }

    var isSmartKuwoEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isSmartKuwoEnabled, forKey: Self.smartKuwoStorageKey)
            rebuildUnblockConfiguration()
        }
    }

    var isGDSourceEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isGDSourceEnabled, forKey: Self.gdSourceStorageKey)
            rebuildUnblockConfiguration()
        }
    }

    var preferredQualityTitle: String {
        switch preferredQuality {
        case .standard: return "标准"
        case .exhigh: return "极高"
        case .lossless: return "无损"
        case .hires: return "Hi-Res"
        default: return preferredQuality.rawValue
        }
    }

    init(client: NCMClient = NCMClient()) {
        self.client = client

        let savedServer = UserDefaults.standard.string(forKey: Self.serverUrlStorageKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.serverUrl = savedServer

        if let saved = UserDefaults.standard.string(forKey: Self.qualityStorageKey),
           let parsed = SoundQualityType(rawValue: saved) {
            self.preferredQuality = parsed
        } else {
            self.preferredQuality = .exhigh
        }

        if UserDefaults.standard.object(forKey: Self.autoUnblockStorageKey) != nil {
            self.isAutoUnblockEnabled = UserDefaults.standard.bool(forKey: Self.autoUnblockStorageKey)
        } else {
            self.isAutoUnblockEnabled = true
        }

        if UserDefaults.standard.object(forKey: Self.qlmSourceStorageKey) != nil {
            self.isQLMSourceEnabled = UserDefaults.standard.bool(forKey: Self.qlmSourceStorageKey)
        } else {
            self.isQLMSourceEnabled = true
        }

        if UserDefaults.standard.object(forKey: Self.smartKuwoStorageKey) != nil {
            self.isSmartKuwoEnabled = UserDefaults.standard.bool(forKey: Self.smartKuwoStorageKey)
        } else {
            self.isSmartKuwoEnabled = true
        }

        if UserDefaults.standard.object(forKey: Self.gdSourceStorageKey) != nil {
            self.isGDSourceEnabled = UserDefaults.standard.bool(forKey: Self.gdSourceStorageKey)
        } else {
            self.isGDSourceEnabled = true
        }

        if let data = UserDefaults.standard.data(forKey: Self.customSourcesStorageKey),
           let decoded = try? JSONDecoder().decode([CustomUnblockSourceConfig].self, from: data) {
            self.customURLSources = decoded
        }

        if let data = UserDefaults.standard.data(forKey: Self.jsSourcesStorageKey),
           let decoded = try? JSONDecoder().decode([JSScriptSourceConfig].self, from: data) {
            self.jsScriptSources = decoded
        }

        if let savedCookie = KeychainHelper.loadString(forKey: Self.authCookieKeychainKey),
           !savedCookie.isEmpty {
            client.setCookie(savedCookie)
            sessionInitialized = true
        }

        self.client.serverUrl = savedServer.isEmpty ? nil : savedServer
        rebuildUnblockConfiguration()
    }

    // MARK: - Session & Account Authentication

    /// Ensure an anonymous cookie session exists if the user isn't signed in yet.
    func ensureSession() async {
        if sessionInitialized { return }
        if let existingTask = sessionTask {
            await existingTask.value
            return
        }

        let task = Task { @MainActor in
            let existingCookies = client.currentCookies
            if existingCookies["MUSIC_U"] != nil || existingCookies["MUSIC_A"] != nil {
                sessionInitialized = true
                return
            }
            let resp = try? await client.registerAnonimous()
            let updatedCookies = client.currentCookies
            let code = resp?.body["code"] as? Int
            if code == 200 || updatedCookies["MUSIC_U"] != nil || updatedCookies["MUSIC_A"] != nil {
                sessionInitialized = true
            }
        }
        sessionTask = task
        await task.value
        sessionTask = nil
    }

    func refreshAccountStatus() async {
        guard client.currentCookies["MUSIC_U"] != nil else {
            accountProfile = nil
            return
        }
        do {
            let resp = try await client.loginStatus()
            if let profile = Self.parseAccountProfile(from: resp.body) {
                accountProfile = profile
            } else {
                accountProfile = nil
            }
        } catch {
            // Keep existing profile on transient network error
        }
    }

    func createLoginQRSession() async throws -> (key: String, qrURL: String) {
        let keyResp = try await client.loginQrKey()
        let unikey = (keyResp.body["unikey"] as? String)
            ?? ((keyResp.body["data"] as? [String: Any])?["unikey"] as? String)
            ?? ""
        guard !unikey.isEmpty else {
            throw NCMError.invalidResponse(detail: "未能获取登录二维码 Key")
        }
        let createResp = try await client.loginQrCreate(key: unikey, qrimg: false)
        let qrURL = ((createResp.body["data"] as? [String: Any])?["qrurl"] as? String)
            ?? "https://music.163.com/login?codekey=\(unikey)"
        return (unikey, qrURL)
    }

    func checkLoginQRStatus(key: String) async throws -> QRLoginStatus {
        let resp = try await client.loginQrCheck(key: key)
        let code = NCMFormatters.intValue(resp.body["code"]) ?? 0
        switch code {
        case 800:
            return .expired
        case 801:
            return .waitingForScan
        case 802:
            let nickname = resp.body["nickname"] as? String
            return .waitingForConfirm(nickname: nickname)
        case 803:
            if let cookieStr = resp.body["cookie"] as? String, !cookieStr.isEmpty {
                client.setCookie(cookieStr)
            }
            persistCurrentAuthCookies()
            sessionInitialized = true
            client.clearUnblockCache()
            await refreshAccountStatus()
            return .succeeded
        default:
            return .waitingForScan
        }
    }

    func sendCaptcha(phone: String) async throws {
        let resp = try await client.captchaSent(phone: phone)
        let code = NCMFormatters.intValue(resp.body["code"]) ?? 0
        guard code == 200 else {
            let msg = (resp.body["message"] as? String) ?? (resp.body["msg"] as? String) ?? "验证码发送失败(\(code))"
            throw NCMError.networkError(statusCode: code, message: msg)
        }
    }

    func loginWithCellphone(phone: String, captcha: String) async throws {
        let resp = try await client.loginCellphone(phone: phone, captcha: captcha)
        let code = NCMFormatters.intValue(resp.body["code"]) ?? 0
        guard code == 200 else {
            let msg = (resp.body["message"] as? String) ?? (resp.body["msg"] as? String) ?? "登录失败(\(code))"
            throw NCMError.networkError(statusCode: code, message: msg)
        }
        if let cookieStr = resp.body["cookie"] as? String, !cookieStr.isEmpty {
            client.setCookie(cookieStr)
        }
        persistCurrentAuthCookies()
        sessionInitialized = true
        client.clearUnblockCache()
        await refreshAccountStatus()
    }

    func loginWithCookieString(_ rawCookie: String) async throws {
        let trimmed = rawCookie.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw NCMError.invalidResponse(detail: "Cookie 不能为空")
        }
        let normalized = trimmed.contains("=") ? trimmed : "MUSIC_U=\(trimmed)"
        let testClient = NCMClient(cookie: normalized)
        let resp = try await testClient.loginStatus()
        guard let profile = Self.parseAccountProfile(from: resp.body) else {
            throw NCMError.invalidResponse(detail: "Cookie 无效或已过期，未能识别账号信息")
        }

        client.setCookie(normalized)
        persistCurrentAuthCookies()
        accountProfile = profile
        sessionInitialized = true
        client.clearUnblockCache()
    }

    func testServerConnection() async -> String {
        do {
            let resp = try await client.banner()
            let code = NCMFormatters.intValue(resp.body["code"]) ?? resp.status
            if code == 200 {
                let banners = resp.body["banners"] as? [[String: Any]] ?? []
                let mode = (client.serverUrl?.isEmpty == false) ? "后端代理" : "直连加密"
                return "\(mode)连接成功 (\(banners.count) 条 Banner)"
            }
            return "连接异常: code=\(code)"
        } catch {
            return "连接失败: \(error.localizedDescription)"
        }
    }

    func logout() async {
        _ = try? await client.logout()
        KeychainHelper.deleteValue(forKey: Self.authCookieKeychainKey)
        accountProfile = nil
        sessionInitialized = false
        let trimmedServer = serverUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        client = NCMClient(serverUrl: trimmedServer.isEmpty ? nil : trimmedServer)
        rebuildUnblockConfiguration()
    }

    private func persistCurrentAuthCookies() {
        let cookies = client.currentCookies
        let serialized = cookies
            .filter { !$0.value.isEmpty }
            .map { "\($0.key)=\($0.value)" }
            .sorted()
            .joined(separator: "; ")
        if !serialized.isEmpty {
            KeychainHelper.saveString(serialized, forKey: Self.authCookieKeychainKey)
        }
    }

    static func parseAccountProfile(from body: [String: Any]) -> AccountProfile? {
        let accountDict = body["account"] as? [String: Any]
        if let profile = body["profile"] as? [String: Any],
           let userId = NCMFormatters.intValue(profile["userId"]),
           userId > 0 {
            let vipType = NCMFormatters.intValue(profile["vipType"])
                ?? NCMFormatters.intValue(accountDict?["vipType"])
                ?? 0
            let nickname = (profile["nickname"] as? String) ?? "网易云用户"
            let avatar = (profile["avatarUrl"] as? String) ?? ""
            return AccountProfile(
                userId: userId,
                nickname: nickname,
                avatarUrlString: avatar,
                vipType: vipType
            )
        }
        if let accountDict,
           let userId = NCMFormatters.intValue(accountDict["id"]),
           userId > 0 {
            let vipType = NCMFormatters.intValue(accountDict["vipType"]) ?? 0
            return AccountProfile(
                userId: userId,
                nickname: "用户 \(userId)",
                avatarUrlString: "",
                vipType: vipType
            )
        }
        return nil
    }

    // MARK: - Unblock Sources Management

    var activeUnblockSourceNames: [String] {
        client.unblockManager?.sources.map(\.name) ?? []
    }

    func addCustomURLSource(name: String, baseURL: String, urlTemplate: String?) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTemplate = urlTemplate?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedBase.isEmpty else { return }

        let config = CustomUnblockSourceConfig(
            name: trimmedName,
            baseURL: trimmedBase,
            urlTemplate: trimmedTemplate?.isEmpty == true ? nil : trimmedTemplate,
            isEnabled: true
        )
        customURLSources.append(config)
        saveCustomSources()
        rebuildUnblockConfiguration()
    }

    func toggleCustomURLSource(_ id: UUID) {
        guard let idx = customURLSources.firstIndex(where: { $0.id == id }) else { return }
        customURLSources[idx].isEnabled.toggle()
        saveCustomSources()
        rebuildUnblockConfiguration()
    }

    func removeCustomURLSource(_ id: UUID) {
        customURLSources.removeAll { $0.id == id }
        saveCustomSources()
        rebuildUnblockConfiguration()
    }

    func moveCustomURLSources(from source: IndexSet, to destination: Int) {
        Self.moveItems(in: &customURLSources, from: source, to: destination)
        saveCustomSources()
        rebuildUnblockConfiguration()
    }

    func addJSScriptSource(name: String, script: String) {
        let trimmed = script.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let source = JSScriptSource(name: name.isEmpty ? "JS音源" : name, script: trimmed)
        let config = JSScriptSourceConfig(
            name: source.name,
            script: trimmed,
            isEnabled: true,
            isLxFormat: source.isLxFormat
        )
        jsScriptSources.append(config)
        saveJSSources()
        rebuildUnblockConfiguration()
    }

    func toggleJSScriptSource(_ id: UUID) {
        guard let idx = jsScriptSources.firstIndex(where: { $0.id == id }) else { return }
        jsScriptSources[idx].isEnabled.toggle()
        saveJSSources()
        rebuildUnblockConfiguration()
    }

    func removeJSScriptSource(_ id: UUID) {
        jsScriptSources.removeAll { $0.id == id }
        saveJSSources()
        rebuildUnblockConfiguration()
    }

    func moveJSScriptSources(from source: IndexSet, to destination: Int) {
        Self.moveItems(in: &jsScriptSources, from: source, to: destination)
        saveJSSources()
        rebuildUnblockConfiguration()
    }

    private static func moveItems<T>(in array: inout [T], from source: IndexSet, to destination: Int) {
        let moving = source.sorted().map { array[$0] }
        for idx in source.sorted(by: >) {
            array.remove(at: idx)
        }
        let adjustedDest = destination - source.filter { $0 < destination }.count
        let clampedDest = min(max(0, adjustedDest), array.count)
        array.insert(contentsOf: moving, at: clampedDest)
    }

    func clearUnblockCache() {
        resolvedUnblockCache.removeAll()
        client.clearUnblockCache()
    }

    func rebuildUnblockConfiguration() {
        let manager = buildUnblockManager(expectedDurationSeconds: 0)
        client.unblockManager = manager
        // Disable SDK internal autoUnblock so NCMService handles trial detection (freeTrialInfo + freeTimeTrialPrivilege)
        // and duration-aware matching without SDK's 300s empty-cache lockouts (matching glMusic desktop strategy).
        client.autoUnblock = false
        clearUnblockCache()
    }

    private func buildUnblockManager(expectedDurationSeconds: Int) -> UnblockManager {
        let manager = UnblockManager()

        for js in jsScriptSources where js.isEnabled {
            let source = JSScriptSource(name: js.name, script: js.script)
            manager.register(source)
        }

        for custom in customURLSources where custom.isEnabled {
            let source = CustomURLSource(
                name: custom.name,
                baseURL: custom.baseURL,
                urlTemplate: custom.urlTemplate
            )
            manager.register(source)
        }

        let trimmedServer = serverUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedServer.isEmpty {
            manager.register(ServerUnblockSource(serverUrl: trimmedServer, mode: .match))
            manager.register(ServerUnblockSource(serverUrl: trimmedServer, mode: .ncmget))
        }

        if isQLMSourceEnabled {
            manager.register(ServerUnblockSource(name: "七零喵", serverUrl: Self.builtInQLMServerURL, mode: .match))
        }

        if isGDSourceEnabled {
            manager.register(ServerUnblockSource.gd(name: "GD音乐台"))
        }

        if isSmartKuwoEnabled {
            manager.register(SmartKuwoUnblockSource(expectedDurationSeconds: expectedDurationSeconds))
            manager.register(OuterCDNUnblockSource())
        }

        return manager
    }

    /// Runs all enabled unblock sources in diagnostic mode for a song ID,
    /// returning per-source/per-platform results and detailed logs.
    func diagnoseUnblock(
        songId: Int,
        quality: String = "320"
    ) async -> (songTitle: String, items: [UnblockDiagnosticItem], logs: [String]) {
        var songName: String?
        var artistName: String?
        var durationSec = 0
        var titleSummary = "歌曲 ID: \(songId)"

        if let detail = try? await fetchSongDetail(id: songId) {
            songName = detail.name
            artistName = detail.artistsText
            durationSec = detail.durationMs / 1000
            titleSummary = "\(detail.name) - \(detail.artistsText)"
        }

        var items: [UnblockDiagnosticItem] = []
        var logs: [String] = []

        for js in jsScriptSources where js.isEnabled {
            let source = JSScriptSource(name: js.name, script: js.script)
            source.testMode = true
            source.logHandler = { msg in
                Task { @MainActor in
                    logs.append(msg)
                }
            }
            let simpleOrFallback = try? await source.match(
                id: songId,
                title: songName,
                artist: artistName,
                quality: quality
            )
            if !source.testPlatformResults.isEmpty {
                for (platform, url) in source.testPlatformResults.sorted(by: { $0.key < $1.key }) {
                    items.append(UnblockDiagnosticItem(
                        sourceName: js.name,
                        platformKey: platform,
                        success: !url.isEmpty,
                        detail: url.isEmpty ? "未匹配到" : url,
                        url: url
                    ))
                }
            } else {
                let url = simpleOrFallback?.url ?? ""
                items.append(UnblockDiagnosticItem(
                    sourceName: js.name,
                    platformKey: "",
                    success: !url.isEmpty,
                    detail: url.isEmpty ? "未匹配到" : url,
                    url: url
                ))
            }
        }

        for custom in customURLSources where custom.isEnabled {
            let source = CustomURLSource(name: custom.name, baseURL: custom.baseURL, urlTemplate: custom.urlTemplate)
            do {
                let res = try await source.match(id: songId, title: songName, artist: artistName, quality: quality)
                items.append(UnblockDiagnosticItem(
                    sourceName: custom.name,
                    platformKey: "",
                    success: !res.url.isEmpty,
                    detail: res.url.isEmpty ? "返回空 URL" : res.url,
                    url: res.url
                ))
            } catch {
                items.append(UnblockDiagnosticItem(
                    sourceName: custom.name,
                    platformKey: "",
                    success: false,
                    detail: error.localizedDescription,
                    url: ""
                ))
            }
        }

        let trimmedServer = serverUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedServer.isEmpty {
            for mode in [ServerUnblockSource.Mode.match, .ncmget] {
                let source = ServerUnblockSource(serverUrl: trimmedServer, mode: mode)
                do {
                    let res = try await source.match(id: songId, title: songName, artist: artistName, quality: quality)
                    items.append(UnblockDiagnosticItem(
                        sourceName: source.name,
                        platformKey: "",
                        success: !res.url.isEmpty,
                        detail: res.url.isEmpty ? "返回空 URL" : res.url,
                        url: res.url
                    ))
                } catch {
                    items.append(UnblockDiagnosticItem(
                        sourceName: source.name,
                        platformKey: "",
                        success: false,
                        detail: error.localizedDescription,
                        url: ""
                    ))
                }
            }
        }

        if isQLMSourceEnabled {
            let source = ServerUnblockSource(name: "七零喵", serverUrl: Self.builtInQLMServerURL, mode: .match)
            do {
                let res = try await source.match(id: songId, title: songName, artist: artistName, quality: quality)
                items.append(UnblockDiagnosticItem(
                    sourceName: source.name,
                    platformKey: "",
                    success: !res.url.isEmpty,
                    detail: res.url.isEmpty ? "返回空 URL（服务端可能不可用或未收录）" : res.url,
                    url: res.url
                ))
            } catch {
                items.append(UnblockDiagnosticItem(
                    sourceName: source.name,
                    platformKey: "",
                    success: false,
                    detail: error.localizedDescription,
                    url: ""
                ))
            }
        }

        if isGDSourceEnabled {
            let source = ServerUnblockSource.gd(name: "GD音乐台")
            do {
                let res = try await source.match(id: songId, title: songName, artist: artistName, quality: quality)
                items.append(UnblockDiagnosticItem(
                    sourceName: source.name,
                    platformKey: "",
                    success: !res.url.isEmpty,
                    detail: res.url.isEmpty ? "返回空 URL（服务端可能不可用或未收录）" : res.url,
                    url: res.url
                ))
            } catch {
                items.append(UnblockDiagnosticItem(
                    sourceName: source.name,
                    platformKey: "",
                    success: false,
                    detail: error.localizedDescription,
                    url: ""
                ))
            }
        }

        if isSmartKuwoEnabled {
            let kuwoSource = SmartKuwoUnblockSource(expectedDurationSeconds: durationSec)
            do {
                let res = try await kuwoSource.match(id: songId, title: songName, artist: artistName, quality: quality)
                items.append(UnblockDiagnosticItem(
                    sourceName: res.platform.isEmpty ? kuwoSource.name : res.platform,
                    platformKey: "",
                    success: !res.url.isEmpty,
                    detail: res.url.isEmpty ? "未匹配到符合原曲歌手/时长的音源" : res.url,
                    url: res.url
                ))
            } catch {
                items.append(UnblockDiagnosticItem(
                    sourceName: kuwoSource.name,
                    platformKey: "",
                    success: false,
                    detail: error.localizedDescription,
                    url: ""
                ))
            }

            let outerSource = OuterCDNUnblockSource()
            do {
                let res = try await outerSource.match(id: songId, title: songName, artist: artistName, quality: quality)
                items.append(UnblockDiagnosticItem(
                    sourceName: outerSource.name,
                    platformKey: "",
                    success: !res.url.isEmpty,
                    detail: res.url.isEmpty ? "外链返回 404（VIP 受限）" : res.url,
                    url: res.url
                ))
            } catch {
                items.append(UnblockDiagnosticItem(
                    sourceName: outerSource.name,
                    platformKey: "",
                    success: false,
                    detail: error.localizedDescription,
                    url: ""
                ))
            }
        }

        return (titleSummary, items, logs)
    }

    private func saveCustomSources() {
        if let encoded = try? JSONEncoder().encode(customURLSources) {
            UserDefaults.standard.set(encoded, forKey: Self.customSourcesStorageKey)
        }
    }

    private func saveJSSources() {
        if let encoded = try? JSONEncoder().encode(jsScriptSources) {
            UserDefaults.standard.set(encoded, forKey: Self.jsSourcesStorageKey)
        }
    }

    // MARK: - Recommend Tab

    func fetchBanners() async throws -> [NCMBanner] {
        await ensureSession()
        let resp = try await client.banner(type: .iphone)
        let list = resp.body["banners"] as? [[String: Any]] ?? []
        return list.enumerated().compactMap { NCMBanner(dict: $0.element, index: $0.offset) }
    }

    func fetchPersonalizedPlaylists(limit: Int = 12) async throws -> [NCMPlaylist] {
        await ensureSession()
        let resp = try await client.personalized(limit: limit)
        let list = resp.body["result"] as? [[String: Any]] ?? []
        return list.compactMap(NCMPlaylist.init(dict:))
    }

    func fetchPersonalizedNewsongs(limit: Int = 12) async throws -> [NCMSong] {
        await ensureSession()
        let resp = try await client.personalizedNewsong(limit: limit)
        let list = (resp.body["result"] as? [[String: Any]])
            ?? (resp.body["data"] as? [[String: Any]])
            ?? []
        return list.compactMap(NCMSong.init(dict:))
    }

    func fetchNewestAlbums() async throws -> [NCMAlbum] {
        await ensureSession()
        let resp = try await client.albumNewest()
        let list = resp.body["albums"] as? [[String: Any]] ?? []
        return list.compactMap(NCMAlbum.init(dict:))
    }

    // MARK: - New Songs & New Albums Tab

    func fetchTopSongs(type: TopSongType) async throws -> [NCMSong] {
        await ensureSession()
        let resp = try await client.topSong(type: type)
        let list = (resp.body["data"] as? [[String: Any]])
            ?? (resp.body["result"] as? [[String: Any]])
            ?? []
        return list.compactMap(NCMSong.init(dict:))
    }

    func fetchNewAlbums(
        area: AlbumListArea,
        limit: Int = 30,
        offset: Int = 0
    ) async throws -> (albums: [NCMAlbum], total: Int) {
        await ensureSession()
        let resp = try await client.albumNew(area: area, limit: limit, offset: offset)
        let list = (resp.body["albums"] as? [[String: Any]])
            ?? (resp.body["monthData"] as? [[String: Any]])
            ?? []
        let total = NCMFormatters.intValue(resp.body["total"]) ?? list.count
        return (list.compactMap(NCMAlbum.init(dict:)), total)
    }

    // MARK: - Playlists Tab

    func fetchHotPlaylistTags() async throws -> [NCMPlaylistCategory] {
        await ensureSession()
        let resp = try await client.playlistHot()
        let list = resp.body["tags"] as? [[String: Any]] ?? []
        return list.compactMap(NCMPlaylistCategory.init(dict:))
    }

    func fetchPlaylistCatlist() async throws -> (categories: [Int: String], sub: [NCMPlaylistCategory]) {
        await ensureSession()
        let resp = try await client.playlistCatlist()
        var categoryTitles: [Int: String] = [:]
        if let rawCats = resp.body["categories"] as? [String: Any] {
            for (key, value) in rawCats {
                if let intKey = Int(key), let title = value as? String {
                    categoryTitles[intKey] = title
                }
            }
        }
        let subList = resp.body["sub"] as? [[String: Any]] ?? []
        return (categoryTitles, subList.compactMap(NCMPlaylistCategory.init(dict:)))
    }

    func fetchTopPlaylists(
        cat: String,
        order: ListOrder,
        limit: Int = 30,
        offset: Int = 0
    ) async throws -> (playlists: [NCMPlaylist], more: Bool) {
        await ensureSession()
        let resp = try await client.topPlaylist(cat: cat, limit: limit, offset: offset, order: order)
        let list = resp.body["playlists"] as? [[String: Any]] ?? []
        let more = (resp.body["more"] as? Bool) ?? false
        if list.isEmpty, order == .new {
            // The upstream "new" ordering currently returns nothing; fall back to the
            // category feed and sort by most recently updated.
            let fb = try await client.playlistCategoryList(cat: cat, limit: limit, offset: offset)
            let items = (fb.body["playlists"] as? [[String: Any]] ?? [])
                .compactMap(NCMPlaylist.init(dict:))
                .sorted { $0.updateTimeMs > $1.updateTimeMs }
            return (items, !items.isEmpty)
        }
        return (list.compactMap(NCMPlaylist.init(dict:)), more)
    }

    func fetchHighqualityPlaylists(
        cat: String,
        limit: Int = 30,
        lasttime: Int = 0
    ) async throws -> (playlists: [NCMPlaylist], more: Bool, lasttime: Int) {
        await ensureSession()
        let resp = try await client.topPlaylistHighquality(cat: cat, limit: limit, lasttime: lasttime)
        let list = resp.body["playlists"] as? [[String: Any]] ?? []
        let more = (resp.body["more"] as? Bool) ?? false
        let nextLasttime = NCMFormatters.intValue(resp.body["lasttime"]) ?? 0
        return (list.compactMap(NCMPlaylist.init(dict:)), more, nextLasttime)
    }

    // MARK: - Rankings Tab

    func fetchToplistDetail() async throws -> [NCMPlaylist] {
        await ensureSession()
        let resp = try await client.toplistDetail()
        if let list = resp.body["list"] as? [[String: Any]], !list.isEmpty {
            return list.compactMap(NCMPlaylist.init(dict:))
        }
        let fallback = try await client.toplist()
        let list = fallback.body["list"] as? [[String: Any]] ?? []
        return list.compactMap(NCMPlaylist.init(dict:))
    }

    // MARK: - User Playlists

    /// Playlists created by and subscribed to by the logged-in NetEase account.
    func fetchUserPlaylists() async throws -> (created: [NCMPlaylist], subscribed: [NCMPlaylist]) {
        await ensureSession()
        if accountProfile == nil {
            await refreshAccountStatus()
        }
        guard let uid = accountProfile?.userId else { return ([], []) }

        var created: [NCMPlaylist] = []
        var subscribed: [NCMPlaylist] = []
        var offset = 0
        let pageSize = 100
        while true {
            let resp = try await client.userPlaylist(uid: uid, limit: pageSize, offset: offset)
            let list = resp.body["playlist"] as? [[String: Any]] ?? []
            for dict in list {
                guard let playlist = NCMPlaylist(dict: dict) else { continue }
                if (dict["subscribed"] as? Bool) == true {
                    subscribed.append(playlist)
                } else {
                    created.append(playlist)
                }
            }
            let more = (resp.body["more"] as? Bool) ?? false
            if !more || list.count < pageSize { break }
            offset += pageSize
        }
        return (created, subscribed)
    }

    // MARK: - Detail Pages

    func fetchPlaylistDetail(id: Int) async throws -> (
        playlist: NCMPlaylist?,
        tracks: [NCMSong],
        allTrackIds: [Int]
    ) {
        await ensureSession()
        let resp = try await client.playlistDetail(id: id)
        guard let playlistDict = resp.body["playlist"] as? [String: Any] else {
            return (nil, [], [])
        }
        let playlist = NCMPlaylist(dict: playlistDict)
        var tracks = (playlistDict["tracks"] as? [[String: Any]] ?? [])
            .compactMap(NCMSong.init(dict:))
        let allTrackIds = (playlistDict["trackIds"] as? [[String: Any]] ?? [])
            .compactMap { NCMFormatters.intValue($0["id"]) }

        if tracks.isEmpty, !allTrackIds.isEmpty {
            let initialIds = Array(allTrackIds.prefix(100))
            tracks = try await fetchSongs(ids: initialIds)
        }
        return (playlist, tracks, allTrackIds)
    }

    func fetchSongs(ids: [Int]) async throws -> [NCMSong] {
        guard !ids.isEmpty else { return [] }
        await ensureSession()
        let resp = try await client.songDetail(ids: ids)
        let songs = resp.body["songs"] as? [[String: Any]] ?? []
        return songs.compactMap(NCMSong.init(dict:))
    }

    func fetchAlbumDetail(id: Int) async throws -> (album: NCMAlbum?, tracks: [NCMSong]) {
        await ensureSession()
        let resp = try await client.album(id: id)
        let albumDict = resp.body["album"] as? [String: Any]
        let album = albumDict.flatMap(NCMAlbum.init(dict:))
        let songs = (resp.body["songs"] as? [[String: Any]] ?? [])
            .compactMap(NCMSong.init(dict:))
        return (album, songs)
    }

    // MARK: - Song URL & Lyrics

    func fetchSongPlayURL(id: Int, level: SoundQualityType? = nil) async throws -> URL? {
        try await fetchSongPlayInfo(id: id, level: level)?.url
    }

    func invalidateCachedPlayURL(for songId: Int) {
        let prefix = "\(songId)_"
        resolvedUnblockCache = resolvedUnblockCache.filter { !$0.key.hasPrefix(prefix) }
    }

    func fetchSongPlayInfo(
        id: Int,
        level: SoundQualityType? = nil,
        songTitle: String? = nil,
        artistName: String? = nil,
        durationSeconds: Int = 0
    ) async throws -> SongPlayInfo? {
        await ensureSession()
        let chosenLevel = level ?? preferredQuality

        var resolved = await resolveSongPlayInfoForLevel(
            id: id,
            level: chosenLevel,
            songTitle: songTitle,
            artistName: artistName,
            durationSeconds: durationSeconds
        )

        // 与 Mac 版同步：原音质失败或仅拿到试听时降级 standard 完整重试，仍为空则保留原试听兜底
        if (resolved == nil || resolved?.isFreeTrial == true), chosenLevel != .standard {
            let trialFallback = resolved
            let standardResolved = await resolveSongPlayInfoForLevel(
                id: id,
                level: .standard,
                songTitle: songTitle,
                artistName: artistName,
                durationSeconds: durationSeconds
            )
            if let standardResolved {
                resolved = standardResolved
            } else if let trialFallback {
                resolved = trialFallback
            }
        }

        return resolved
    }

    private func resolveSongPlayInfoForLevel(
        id: Int,
        level: SoundQualityType,
        songTitle: String?,
        artistName: String?,
        durationSeconds: Int
    ) async -> SongPlayInfo? {
        let v1Resp = try? await client.songUrlV1(ids: [id], level: level)
        let officialInfo = v1Resp.flatMap { Self.extractPlayInfo(from: $0) }
        let isSnippet = officialInfo == nil || officialInfo?.isFreeTrial == true

        if !isSnippet {
            return officialInfo
        }

        // 检测到试听或空链接：启动智能换源（按队列优先级 + URL/时长校验）
        if isAutoUnblockEnabled,
           let unblocked = await resolveWithUnblockManager(
               id: id,
               title: songTitle,
               artist: artistName,
               durationSeconds: durationSeconds,
               preferredLevel: level
           ) {
            return unblocked
        }

        // 官方 V1 与换源均未拿到链接时，兜底旧版 320K 接口
        if officialInfo == nil,
           let legacyResp = try? await client.songUrl(ids: [id], br: 320_000),
           let legacyInfo = Self.extractPlayInfo(from: legacyResp) {
            return legacyInfo
        }

        return officialInfo
    }

    private func resolveWithUnblockManager(
        id: Int,
        title: String?,
        artist: String?,
        durationSeconds: Int,
        preferredLevel: SoundQualityType
    ) async -> SongPlayInfo? {
        let now = Date()
        let cacheKey = "\(id)_\(preferredLevel.rawValue)"
        if let cached = resolvedUnblockCache[cacheKey],
           now.timeIntervalSince(cached.cachedAt) < unblockCacheTTL {
            return cached.info
        }

        var resolvedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var resolvedArtist = artist?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var resolvedDuration = durationSeconds

        if resolvedTitle.isEmpty || resolvedArtist.isEmpty || resolvedDuration <= 0 {
            if let detail = try? await fetchSongDetail(id: id) {
                if resolvedTitle.isEmpty { resolvedTitle = detail.name }
                if resolvedArtist.isEmpty { resolvedArtist = detail.artistsText }
                if resolvedDuration <= 0 { resolvedDuration = detail.durationMs / 1000 }
            }
        }

        let manager = buildUnblockManager(expectedDurationSeconds: resolvedDuration)
        guard !manager.sources.isEmpty else { return nil }

        let expectedDuration = Double(resolvedDuration)
        let validator: @Sendable (String) async -> Bool = { urlString in
            guard Self.isPlayableRemoteURL(urlString) else { return false }
            return await Self.isFullLength(urlString: urlString, expectedDuration: expectedDuration)
        }

        let targetQuality = Self.unblockQualityString(for: preferredLevel)
        var matched = await manager.matchVerified(
            id: id,
            title: resolvedTitle,
            artist: resolvedArtist,
            quality: targetQuality,
            validator: validator
        )
        if matched == nil, targetQuality != "320" {
            matched = await manager.matchVerified(
                id: id,
                title: resolvedTitle,
                artist: resolvedArtist,
                quality: "320",
                validator: validator
            )
        }

        guard let result = matched,
              let url = Self.normalizeAudioURL(result.url) else {
            return nil
        }

        let info = SongPlayInfo(
            url: url,
            isUnblocked: true,
            sourcePlatform: result.platform,
            isFreeTrial: false,
            freeTrialSeconds: nil
        )
        resolvedUnblockCache[cacheKey] = (info: info, cachedAt: now)
        return info
    }

    /// 换源音质映射（与 Mac 版一致）
    nonisolated static func unblockQualityString(for quality: SoundQualityType) -> String {
        switch quality {
        case .standard:
            return "128"
        case .exhigh:
            return "320"
        case .lossless:
            return "flac"
        case .hires, .jyeffect, .sky, .jymaster:
            return "999"
        }
    }

    /// 远程播放链接基础合法性校验（与 Mac 版一致）
    nonisolated static func isPlayableRemoteURL(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            return false
        }
        return true
    }

    /// 换源链接时长校验：明显短于歌曲时长判定为试听片段；读不到时长则放行（与 Mac 版一致）
    nonisolated static func isFullLength(urlString: String, expectedDuration: Double) async -> Bool {
        guard expectedDuration > 60, let url = URL(string: urlString) else { return true }
        let asset = AVURLAsset(url: url)
        let duration = try? await asset.load(.duration)
        guard let seconds = duration?.seconds, seconds.isFinite, seconds > 0 else { return true }
        return seconds >= expectedDuration * 0.8
    }

    /// 音频 URL 规范化：网易云音乐域名升级 HTTPS，第三方直链保持原协议（与 Mac 版一致）
    nonisolated static func normalizeAudioURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else { return nil }
        if url.scheme?.lowercased() == "http",
           let host = url.host?.lowercased(),
           host.hasSuffix(".music.126.net") || host == "music.126.net" {
            return NCMFormatters.httpsURL(from: trimmed) ?? url
        }
        return url
    }

    func fetchSongDetail(id: Int) async throws -> NCMSong? {
        await ensureSession()
        let resp = try await client.songDetail(ids: [id])
        let songs = resp.body["songs"] as? [[String: Any]] ?? []
        return songs.first.flatMap(NCMSong.init(dict:))
    }

    func fetchRawLyrics(id: Int) async throws -> NCMRawLyrics? {
        await ensureSession()
        // lyric/new carries yrc (per-word timing) when the song has it;
        // fall back to the plain lyric endpoint otherwise.
        if let resp = try? await client.lyricNew(id: id) {
            let lrcText = (resp.body["lrc"] as? [String: Any])?["lyric"] as? String ?? ""
            let tlyricText = (resp.body["tlyric"] as? [String: Any])?["lyric"] as? String
            let yrcText = (resp.body["yrc"] as? [String: Any])?["lyric"] as? String
            let raw = NCMRawLyrics(lrc: lrcText, tlyric: tlyricText, yrc: yrcText)
            if !raw.isEmpty || !(yrcText ?? "").isEmpty {
                return raw
            }
        }
        let resp = try await client.lyric(id: id)
        let lrcText = (resp.body["lrc"] as? [String: Any])?["lyric"] as? String ?? ""
        let tlyricText = (resp.body["tlyric"] as? [String: Any])?["lyric"] as? String
        let raw = NCMRawLyrics(lrc: lrcText, tlyric: tlyricText)
        return raw.isEmpty ? nil : raw
    }

    func fetchMatchedRawLyrics(for song: NCMSong) async throws -> NCMRawLyrics? {
        if let onlineId = song.onlineSongId {
            return try await fetchRawLyrics(id: onlineId)
        }

        let trimmedTitle = song.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return nil }

        let trimmedArtist = song.artistsText.trimmingCharacters(in: .whitespacesAndNewlines)
        let useArtist = !trimmedArtist.isEmpty && trimmedArtist != "未知歌手" && trimmedArtist.lowercased() != "unknown"
        let keywords = useArtist ? "\(trimmedTitle) \(trimmedArtist)" : trimmedTitle

        let result = try await searchSongs(keywords: keywords, limit: 8)
        guard let matched = NCMLyricParser.pickBestMatchingSong(
            forTitle: trimmedTitle,
            artist: song.artistsText,
            durationMs: song.durationMs,
            from: result.songs
        ) else {
            return nil
        }

        return try await fetchRawLyrics(id: matched.id)
    }

    func fetchLyricPayload(id: Int) async throws -> NCMLyricPayload {
        try await fetchRawLyrics(id: id)?.toPayload() ?? .empty
    }

    func fetchLyric(id: Int) async throws -> String {
        await ensureSession()
        let resp = try await client.lyric(id: id)
        if let lrc = resp.body["lrc"] as? [String: Any],
           let text = lrc["lyric"] as? String,
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text
        }
        return ""
    }

    // MARK: - Search & Artist

    func fetchSearchDefault() async throws -> (showKeyword: String, realKeyword: String) {
        await ensureSession()
        let resp = try await client.searchDefault()
        let data = resp.body["data"] as? [String: Any]
        let showKeyword = (data?["showKeyword"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let realKeyword = (data?["realkeyword"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (
            showKeyword: showKeyword.isEmpty ? realKeyword : showKeyword,
            realKeyword: realKeyword.isEmpty ? showKeyword : realKeyword
        )
    }

    func fetchHotSearch() async throws -> [NCMHotSearchItem] {
        await ensureSession()
        let resp = try await client.searchHotDetail()
        if let data = resp.body["data"] as? [[String: Any]], !data.isEmpty {
            return data.enumerated().compactMap { NCMHotSearchItem(dict: $0.element, rank: $0.offset + 1) }
        }
        let fallback = try await client.searchHot()
        let result = fallback.body["result"] as? [String: Any]
        let hots = result?["hots"] as? [[String: Any]] ?? []
        return hots.enumerated().compactMap { NCMHotSearchItem(dict: $0.element, rank: $0.offset + 1) }
    }

    func fetchSearchSuggestions(keywords: String) async throws -> [NCMSearchSuggestion] {
        let trimmed = keywords.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        await ensureSession()
        let resp = try await client.searchSuggest(keywords: trimmed, type: .mobile)
        let result = resp.body["result"] as? [String: Any]
        if let matches = result?["allMatch"] as? [[String: Any]] {
            return matches.compactMap(NCMSearchSuggestion.init(dict:))
        }
        return []
    }

    func searchSongs(
        keywords: String,
        limit: Int = 30,
        offset: Int = 0
    ) async throws -> (songs: [NCMSong], hasMore: Bool) {
        await ensureSession()
        let resp = try await client.cloudsearch(keywords: keywords, type: .single, limit: limit, offset: offset)
        let result = resp.body["result"] as? [String: Any] ?? [:]
        let list = result["songs"] as? [[String: Any]] ?? []
        let total = NCMFormatters.intValue(result["songCount"]) ?? list.count
        let songs = list.compactMap(NCMSong.init(dict:))
        return (songs, offset + songs.count < total && !songs.isEmpty)
    }

    func searchPlaylists(
        keywords: String,
        limit: Int = 30,
        offset: Int = 0
    ) async throws -> (playlists: [NCMPlaylist], hasMore: Bool) {
        await ensureSession()
        let resp = try await client.cloudsearch(keywords: keywords, type: .playlist, limit: limit, offset: offset)
        let result = resp.body["result"] as? [String: Any] ?? [:]
        let list = result["playlists"] as? [[String: Any]] ?? []
        let total = NCMFormatters.intValue(result["playlistCount"]) ?? list.count
        let playlists = list.compactMap(NCMPlaylist.init(dict:))
        return (playlists, offset + playlists.count < total && !playlists.isEmpty)
    }

    func searchAlbums(
        keywords: String,
        limit: Int = 30,
        offset: Int = 0
    ) async throws -> (albums: [NCMAlbum], hasMore: Bool) {
        await ensureSession()
        let resp = try await client.cloudsearch(keywords: keywords, type: .album, limit: limit, offset: offset)
        let result = resp.body["result"] as? [String: Any] ?? [:]
        let list = result["albums"] as? [[String: Any]] ?? []
        let total = NCMFormatters.intValue(result["albumCount"]) ?? list.count
        let albums = list.compactMap(NCMAlbum.init(dict:))
        return (albums, offset + albums.count < total && !albums.isEmpty)
    }

    func searchArtists(
        keywords: String,
        limit: Int = 30,
        offset: Int = 0
    ) async throws -> (artists: [NCMArtist], hasMore: Bool) {
        await ensureSession()
        let resp = try await client.cloudsearch(keywords: keywords, type: .artist, limit: limit, offset: offset)
        let result = resp.body["result"] as? [String: Any] ?? [:]
        let list = result["artists"] as? [[String: Any]] ?? []
        let total = NCMFormatters.intValue(result["artistCount"]) ?? list.count
        let artists = list.compactMap(NCMArtist.init(dict:))
        return (artists, offset + artists.count < total && !artists.isEmpty)
    }

    func fetchArtistOverview(id: Int) async throws -> (
        artist: NCMArtist?,
        briefDesc: String,
        hotSongs: [NCMSong],
        albums: [NCMAlbum],
        hasMoreAlbums: Bool
    ) {
        await ensureSession()
        async let infoTask = client.artists(id: id)
        async let albumTask = client.artistAlbum(id: id, limit: 30, offset: 0)

        let infoResp = try await infoTask
        let albumResp = try? await albumTask

        let artistDict = infoResp.body["artist"] as? [String: Any]
        let artist = artistDict.flatMap(NCMArtist.init(dict:))
        let briefDesc = artistDict?["briefDesc"] as? String ?? ""
        let hotSongs = (infoResp.body["hotSongs"] as? [[String: Any]] ?? [])
            .compactMap(NCMSong.init(dict:))
        let albums = (albumResp?.body["hotAlbums"] as? [[String: Any]] ?? [])
            .compactMap(NCMAlbum.init(dict:))
        let moreAlbums = (albumResp?.body["more"] as? Bool) ?? false

        return (artist, briefDesc, hotSongs, albums, moreAlbums)
    }

    func fetchArtistAlbums(id: Int, limit: Int = 30, offset: Int = 0) async throws -> (albums: [NCMAlbum], hasMore: Bool) {
        await ensureSession()
        let resp = try await client.artistAlbum(id: id, limit: limit, offset: offset)
        let albums = (resp.body["hotAlbums"] as? [[String: Any]] ?? [])
            .compactMap(NCMAlbum.init(dict:))
        let more = (resp.body["more"] as? Bool) ?? false
        return (albums, more && !albums.isEmpty)
    }

    // MARK: - Response Parsing Helpers

    static func extractPlayInfo(from response: APIResponse) -> SongPlayInfo? {
        guard let data = response.body["data"] as? [[String: Any]],
              let first = data.first,
              let urlStr = first["url"] as? String,
              !urlStr.isEmpty else {
            return nil
        }
        let isUnblocked = (first["_unblocked"] as? Bool) ?? false
        let platform = first["_unblockedFrom"] as? String
        guard let url = playableURL(from: urlStr, allowHTTP: isUnblocked) else {
            return nil
        }

        let trialRaw = first["freeTrialInfo"]
        let trialDict = trialRaw as? [String: Any]
        let freeTime = first["freeTimeTrialPrivilege"] as? [String: Any]
        let remainTime = NCMFormatters.intValue(freeTime?["remainTime"]) ?? 0
        let hasTrial = !isUnblocked && ((trialRaw != nil && !(trialRaw is NSNull)) || remainTime > 0)
        var trialSeconds: Int?
        if let start = NCMFormatters.intValue(trialDict?["start"]),
           let end = NCMFormatters.intValue(trialDict?["end"]),
           end > start {
            trialSeconds = end - start
        } else if remainTime > 0 {
            trialSeconds = remainTime
        }

        return SongPlayInfo(
            url: url,
            isUnblocked: isUnblocked,
            sourcePlatform: platform,
            isFreeTrial: hasTrial,
            freeTrialSeconds: trialSeconds
        )
    }

    private static func playableURL(from raw: String, allowHTTP: Bool) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if allowHTTP {
            return URL(string: trimmed)
        }
        return NCMFormatters.httpsURL(from: trimmed)
    }
}
