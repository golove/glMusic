//
//  AccountAndUnblockSheet.swift
//  glMusic-ios
//
//  Created by go love on 12/12/26.
//

import CoreImage.CIFilterBuiltins
import NeteaseCloudMusicAPI
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct AccountAndUnblockSheet: View {
    private enum LoginMethod: String, CaseIterable, Identifiable {
        case qr = "扫码登录"
        case phone = "验证码"
        case cookie = "Cookie"
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var modelContext
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?
    @Environment(SongDownloadManager.self) private var downloadManager: SongDownloadManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    @State private var loginMethod: LoginMethod = .qr

    // Backend proxy
    @State private var serverInput: String = ""
    @State private var isTestingConnection = false
    @State private var connectionStatusText: String?

    // QR Login
    @State private var qrKey: String?
    @State private var qrURL: String?
    @State private var qrStatusText: String = "请使用网易云音乐 App 扫码"
    @State private var isLoadingQR = false

    // Phone Login
    @State private var phoneNumber = ""
    @State private var captchaCode = ""
    @State private var captchaCountdown = 0
    @State private var isSendingCaptcha = false
    @State private var isLoggingIn = false

    // Cookie Login
    @State private var cookieInput = ""

    @State private var authMessage: String?

    // Custom / JS Sources
    @State private var showAddCustomSource = false
    @State private var customSourceName = ""
    @State private var customSourceURL = ""
    @State private var customSourceTemplate = ""

    @State private var showAddJSSource = false
    @State private var jsSourceName = ""
    @State private var jsSourceScript = ""
    @State private var showJSFileImporter = false
    @State private var cacheNotice: String?

    // Diagnostics
    @State private var diagSongIdText = ""
    @State private var diagQuality = "320"
    @State private var isDiagnosing = false
    @State private var diagSongTitle = ""
    @State private var diagItems: [UnblockDiagnosticItem] = []
    @State private var diagLogs: [String] = []

    var body: some View {
        NavigationStack {
            Form {
                themeSection
                offlineStorageSection
                accountSection
                unblockSection
                diagnosticsSection
                backendProxySection
                qualitySection
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("账号与 VIP 音源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !ncmService.jsScriptSources.isEmpty || !ncmService.customURLSources.isEmpty {
                        EditButton()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                serverInput = ncmService.serverUrl
                if diagSongIdText.isEmpty, let current = player.currentSong, current.id > 0 {
                    diagSongIdText = "\(current.id)"
                } else if diagSongIdText.isEmpty {
                    diagSongIdText = "186016"
                }
            }
            .task(id: "\(ncmService.isLoggedIn)-\(loginMethod.rawValue)") {
                if !ncmService.isLoggedIn && loginMethod == .qr {
                    await startQRLoginFlow()
                }
            }
            .task(id: qrKey) {
                await pollQRStatusLoop()
            }
            .sheet(isPresented: $showAddCustomSource) {
                addCustomSourceSheet
            }
            .sheet(isPresented: $showAddJSSource) {
                addJSSourceSheet
            }
            .fileImporter(
                isPresented: $showJSFileImporter,
                allowedContentTypes: [UTType(filenameExtension: "js") ?? .plainText, .javaScript, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleJSFileImport(result)
            }
        }
        .presentationBackground(.ultraThinMaterial)
    }

    // MARK: - Account Section

    @ViewBuilder
    private var accountSection: some View {
        Section {
            if ncmService.isLoggedIn {
                HStack(spacing: 12) {
                    ArtworkImage(
                        url: ncmService.accountProfile?.avatarURL,
                        cornerRadius: 24,
                        placeholderIcon: "person.crop.circle.fill"
                    )
                    .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(ncmService.accountProfile?.nickname ?? "已登录账号")
                                .font(.headline)

                            if ncmService.accountProfile?.isVIP == true {
                                Text("VIP")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.orange, in: Capsule())
                            }
                        }

                        Text(ncmService.accountProfile?.isVIP == true ? "已启用 VIP 账号权益" : "普通账号（VIP 曲目将结合下方音源解锁）")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()
                }
                .padding(.vertical, 4)

                Button {
                    Task {
                        await ncmService.refreshAccountStatus()
                    }
                } label: {
                    Label("刷新账号状态", systemImage: "arrow.clockwise")
                }

                Button(role: .destructive) {
                    Task {
                        await ncmService.logout()
                        authMessage = nil
                    }
                } label: {
                    Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } else {
                Picker("登录方式", selection: $loginMethod) {
                    ForEach(LoginMethod.allCases) { method in
                        Text(method.rawValue).tag(method)
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))

                switch loginMethod {
                case .qr:
                    qrLoginView
                case .phone:
                    phoneLoginView
                case .cookie:
                    cookieLoginView
                }

                if let authMessage {
                    Text(authMessage)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        } header: {
            Text("网易云音乐账号")
        } footer: {
            if !ncmService.isLoggedIn {
                Text("登录网易云音乐 VIP 账号可直接获取高音质与黑胶 VIP 曲目；若无 VIP 账号，请在下方配置可用的第三方 JS / HTTP 音源或后端代理。")
            }
        }
        .frostedListRowBackground()
    }

    private var qrLoginView: some View {
        VStack(spacing: 12) {
            if isLoadingQR {
                ProgressView("生成二维码...")
                    .frame(height: 168)
            } else if let qrURL, let qrImage = generateQRImage(from: qrURL) {
                Image(uiImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 168, height: 168)
                    .padding(10)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Button("点击生成二维码") {
                    Task { await startQRLoginFlow() }
                }
                .frame(height: 168)
            }

            Text(qrStatusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("刷新二维码") {
                Task { await startQRLoginFlow() }
            }
            .font(.caption.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var phoneLoginView: some View {
        TextField("手机号", text: $phoneNumber)
            .keyboardType(.phonePad)

        HStack {
            TextField("短信验证码", text: $captchaCode)
                .keyboardType(.numberPad)

            Button {
                Task { await sendCaptcha() }
            } label: {
                if isSendingCaptcha {
                    ProgressView().controlSize(.small)
                } else {
                    Text(captchaCountdown > 0 ? "\(captchaCountdown)s" : "获取验证码")
                        .font(.caption.weight(.semibold))
                }
            }
            .disabled(phoneNumber.trimmingCharacters(in: .whitespaces).count < 11 || captchaCountdown > 0 || isSendingCaptcha)
        }

        Button {
            Task { await performPhoneLogin() }
        } label: {
            HStack {
                Spacer()
                if isLoggingIn {
                    ProgressView().controlSize(.small)
                } else {
                    Text("验证码登录")
                        .fontWeight(.semibold)
                }
                Spacer()
            }
        }
        .disabled(phoneNumber.isEmpty || captchaCode.isEmpty || isLoggingIn)
    }

    @ViewBuilder
    private var cookieLoginView: some View {
        TextField("粘贴 MUSIC_U=... 或完整 Cookie", text: $cookieInput, axis: .vertical)
            .lineLimit(3...5)
            .font(.caption)

        Button {
            Task { await performCookieLogin() }
        } label: {
            HStack {
                Spacer()
                if isLoggingIn {
                    ProgressView().controlSize(.small)
                } else {
                    Text("导入 Cookie 并验证")
                        .fontWeight(.semibold)
                }
                Spacer()
            }
        }
        .disabled(cookieInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoggingIn)
    }

    // MARK: - Unblock Section

    @ViewBuilder
    private var unblockSection: some View {
        @Bindable var service = ncmService

        Section {
            Toggle("自动匹配可用音源", isOn: $service.isAutoUnblockEnabled)

            Toggle("内置七零喵音源", isOn: $service.isQLMSourceEnabled)
                .disabled(!ncmService.isAutoUnblockEnabled)

            Toggle("内置 GD 音乐台音源", isOn: $service.isGDSourceEnabled)
                .disabled(!ncmService.isAutoUnblockEnabled)

            Toggle("内置酷我智能匹配（防翻唱/校验时长）", isOn: $service.isSmartKuwoEnabled)
                .disabled(!ncmService.isAutoUnblockEnabled)

            if !ncmService.jsScriptSources.isEmpty {
                ForEach(ncmService.jsScriptSources) { source in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(source.name)
                                    .font(.subheadline.weight(.medium))
                                Text(source.isLxFormat ? "洛雪插件" : "JS脚本")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.indigo)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(.indigo.opacity(0.12), in: Capsule())
                            }
                            Text("\(source.script.count) 字符")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { source.isEnabled },
                            set: { _ in ncmService.toggleJSScriptSource(source.id) }
                        ))
                        .labelsHidden()
                    }
                }
                .onDelete { offsets in
                    for idx in offsets.sorted(by: >) {
                        ncmService.removeJSScriptSource(ncmService.jsScriptSources[idx].id)
                    }
                }
                .onMove { source, destination in
                    ncmService.moveJSScriptSources(from: source, to: destination)
                }
            }

            if !ncmService.customURLSources.isEmpty {
                ForEach(ncmService.customURLSources) { source in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(source.name)
                                .font(.subheadline.weight(.medium))
                            Text(source.baseURL)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { source.isEnabled },
                            set: { _ in ncmService.toggleCustomURLSource(source.id) }
                        ))
                        .labelsHidden()
                    }
                }
                .onDelete { offsets in
                    for idx in offsets.sorted(by: >) {
                        ncmService.removeCustomURLSource(ncmService.customURLSources[idx].id)
                    }
                }
                .onMove { source, destination in
                    ncmService.moveCustomURLSources(from: source, to: destination)
                }
            }

            Button {
                customSourceName = ""
                customSourceURL = ""
                customSourceTemplate = ""
                showAddCustomSource = true
            } label: {
                Label("添加自定义 HTTP 音源", systemImage: "plus.circle")
            }

            Button {
                showJSFileImporter = true
            } label: {
                Label("从文件导入 JS / 洛雪音源", systemImage: "doc.badge.plus")
            }

            Button {
                jsSourceName = ""
                jsSourceScript = ""
                showAddJSSource = true
            } label: {
                Label("粘贴 JS 音源脚本", systemImage: "chevron.left.forwardslash.chevron.right")
            }

            Button {
                ncmService.clearUnblockCache()
                cacheNotice = "已清除匹配缓存，正在重试当前歌曲..."
                if player.currentSong != nil {
                    player.retryCurrentSong(using: ncmService)
                }
            } label: {
                Label("清除缓存并重试当前歌曲", systemImage: "arrow.triangle.2.circlepath")
            }

            if let cacheNotice {
                Text(cacheNotice)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("VIP / 灰色歌曲音源解锁（当前 \(ncmService.activeUnblockSourceNames.count) 个启用）")
        } footer: {
            Text("匹配优先级：JS 插件 → 自定义 HTTP → 后端解灰(match/ncmget) → 七零喵 → GD 音乐台 → 酷我智能匹配。注意：内置音源均为外部公共接口，如不可用可导入洛雪 .js 音源、自定义 HTTP 音源或配置后端服务。")
        }
        .frostedListRowBackground()
    }

    // MARK: - Diagnostics Section

    @ViewBuilder
    private var diagnosticsSection: some View {
        Section {
            HStack {
                TextField("歌曲 ID", text: $diagSongIdText)
                    .keyboardType(.numberPad)

                Picker("", selection: $diagQuality) {
                    Text("128k").tag("128")
                    Text("320k").tag("320")
                    Text("FLAC").tag("flac")
                }
                .pickerStyle(.menu)

                Button {
                    Task { await runDiagnostics() }
                } label: {
                    if isDiagnosing {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("测试")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .disabled(isDiagnosing || Int(diagSongIdText.trimmingCharacters(in: .whitespaces)) == nil)
            }

            if !diagSongTitle.isEmpty {
                Text(diagSongTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(diagItems) { item in
                HStack(spacing: 10) {
                    Image(systemName: item.success ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(item.success ? Color.green : Color.red)
                        .font(.caption)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.platformKey.isEmpty ? item.sourceName : "\(item.sourceName) · \(item.platformKey)")
                            .font(.caption.weight(.semibold))
                        Text(item.detail)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    Spacer()

                    if item.success, let url = URL(string: item.url), let songId = Int(diagSongIdText) {
                        Button {
                            player.playUnblockedURL(
                                url,
                                for: songId,
                                title: diagSongTitle.isEmpty ? "曲目 \(songId)" : diagSongTitle,
                                sourceLabel: item.platformKey.isEmpty ? item.sourceName : "\(item.sourceName)(\(item.platformKey))"
                            )
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.caption)
                                .padding(7)
                                .background(accent.opacity(0.14), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !diagLogs.isEmpty {
                DisclosureGroup("调试日志 (\(diagLogs.count) 条)") {
                    ForEach(Array(diagLogs.enumerated()), id: \.offset) { _, log in
                        Text(log)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("音源诊断测试")
        } footer: {
            Text("可一键排查每个音源及洛雪多平台对指定歌曲的真实匹配情况，匹配成功后可直接点击播放。")
        }
        .frostedListRowBackground()
    }

    @ViewBuilder
    private var themeSection: some View {
        if let themeManager {
            @Bindable var manager = themeManager

            Section {
                NavigationLink {
                    ThemePickerContentView()
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: themeManager.currentTheme.previewColors,
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 24, height: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("配色主题")
                                .font(.subheadline)
                            Text(themeManager.currentTheme.subtitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(themeManager.currentTheme.title)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Picker("外观模式", selection: $manager.appearanceMode) {
                    ForEach(AppAppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
            } header: {
                Text("主题与外观")
            }
            .frostedListRowBackground()
        }
    }

    @ViewBuilder
    private var offlineStorageSection: some View {
        if let downloadManager {
            let bytes = LocalMusicStorage.totalStorageBytes()
            let formattedSize = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)

            Section {
                HStack {
                    Label("已下载歌曲", systemImage: "arrow.down.circle.fill")
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(downloadManager.downloadedCount) 首 · \(formattedSize)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if downloadManager.downloadedCount > 0 {
                    Button(role: .destructive) {
                        downloadManager.deleteAllDownloads(modelContext: modelContext)
                    } label: {
                        Label("清空全部已下载歌曲", systemImage: "trash")
                    }
                }
            } header: {
                Text("离线下载")
            } footer: {
                Text("下载的歌曲会保存在「音乐库 → 本地音乐」，播放时自动优先使用本地离线文件。")
            }
            .frostedListRowBackground()
        }
    }

    // MARK: - Backend Proxy Section

    @ViewBuilder
    private var backendProxySection: some View {
        Section {
            TextField("后端地址（留空则直连，如 http://localhost:3000）", text: $serverInput)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            HStack {
                Text(ncmService.serverUrl.isEmpty ? "当前：客户端直连加密模式" : "当前：后端代理模式")
                    .font(.caption)
                    .foregroundStyle(ncmService.serverUrl.isEmpty ? Color.secondary : Color.green)
                Spacer()
                Button("应用地址") {
                    ncmService.serverUrl = serverInput
                }
                .font(.caption.weight(.semibold))
                .disabled(serverInput.trimmingCharacters(in: .whitespacesAndNewlines) == ncmService.serverUrl)
            }

            Button {
                Task {
                    ncmService.serverUrl = serverInput
                    isTestingConnection = true
                    connectionStatusText = await ncmService.testServerConnection()
                    isTestingConnection = false
                }
            } label: {
                HStack {
                    Label("测试服务连接", systemImage: "network")
                    Spacer()
                    if isTestingConnection {
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .disabled(isTestingConnection)

            if let connectionStatusText {
                Text(connectionStatusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Node 后端代理（可选）")
        } footer: {
            Text("若部署了 NeteaseCloudMusicApi 后端服务，填入地址后将自动启用代理请求及后端解灰接口（/song/url/match 与 /song/url/ncmget）。")
        }
        .frostedListRowBackground()
    }

    // MARK: - Quality Section

    private var qualitySection: some View {
        @Bindable var service = ncmService

        return Section("在线播放音质") {
            Picker("偏好音质", selection: $service.preferredQuality) {
                Text("标准 (128k)").tag(SoundQualityType.standard)
                Text("极高 (320k)").tag(SoundQualityType.exhigh)
                Text("无损 (FLAC)").tag(SoundQualityType.lossless)
                Text("Hi-Res").tag(SoundQualityType.hires)
            }
        }
        .frostedListRowBackground()
    }

    // MARK: - Sub-sheets

    private var addCustomSourceSheet: some View {
        NavigationStack {
            Form {
                Section("音源信息") {
                    TextField("名称（如：备用音源）", text: $customSourceName)
                    TextField("基础 URL（如：https://example.com/api.php）", text: $customSourceURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("可选 URL 模板（支持 {id} {quality} {br}）", text: $customSourceTemplate)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .frostedListRowBackground()
                Section {
                    Text("不填模板时默认请求：{baseURL}?types=url&id={id}&br={quality}")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frostedListRowBackground()
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("添加 HTTP 音源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { showAddCustomSource = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("添加") {
                        ncmService.addCustomURLSource(
                            name: customSourceName,
                            baseURL: customSourceURL,
                            urlTemplate: customSourceTemplate
                        )
                        showAddCustomSource = false
                    }
                    .disabled(customSourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || customSourceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var addJSSourceSheet: some View {
        NavigationStack {
            Form {
                Section("JS 音源脚本") {
                    TextField("名称（可选，自动识别 @name）", text: $jsSourceName)
                    TextEditor(text: $jsSourceScript)
                        .font(.caption.monospaced())
                        .frame(minHeight: 200)
                }
                .frostedListRowBackground()
                Section {
                    Text("支持洛雪音乐插件格式（globalThis.lx）或导出 getUrl(songId, quality) 的简单脚本。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frostedListRowBackground()
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("导入 JS 音源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { showAddJSSource = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("导入") {
                        ncmService.addJSScriptSource(name: jsSourceName, script: jsSourceScript)
                        showAddJSSource = false
                    }
                    .disabled(jsSourceScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    // MARK: - Actions

    private func runDiagnostics() async {
        guard let songId = Int(diagSongIdText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return
        }
        isDiagnosing = true
        diagItems = []
        diagLogs = []
        let res = await ncmService.diagnoseUnblock(songId: songId, quality: diagQuality)
        diagSongTitle = res.songTitle
        diagItems = res.items
        diagLogs = res.logs
        isDiagnosing = false
    }

    private func startQRLoginFlow() async {
        isLoadingQR = true
        authMessage = nil
        qrStatusText = "正在获取二维码..."
        do {
            let session = try await ncmService.createLoginQRSession()
            if !Task.isCancelled {
                qrURL = session.qrURL
                qrKey = session.key
                qrStatusText = "请使用网易云音乐 App 扫码登录"
            }
        } catch {
            if !Task.isCancelled {
                qrStatusText = "二维码获取失败，请点击刷新"
                authMessage = error.localizedDescription
            }
        }
        isLoadingQR = false
    }

    private func pollQRStatusLoop() async {
        guard let key = qrKey, !ncmService.isLoggedIn else { return }
        while !Task.isCancelled && !ncmService.isLoggedIn {
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
            do {
                let status = try await ncmService.checkLoginQRStatus(key: key)
                switch status {
                case .expired:
                    qrStatusText = "二维码已过期，请点击刷新"
                    return
                case .waitingForScan:
                    qrStatusText = "请使用网易云音乐 App 扫码登录"
                case .waitingForConfirm(let nickname):
                    qrStatusText = "已扫码\(nickname.map { "（\($0)）" } ?? "")，请在手机上确认登录"
                case .succeeded:
                    qrStatusText = "登录成功"
                    if player.isPlayingTrial || player.statusMessage != nil {
                        player.retryCurrentSong(using: ncmService)
                    }
                    return
                }
            } catch {
                // Continue polling on transient failure
            }
        }
    }

    private func sendCaptcha() async {
        let phone = phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !phone.isEmpty else { return }
        isSendingCaptcha = true
        authMessage = nil
        do {
            try await ncmService.sendCaptcha(phone: phone)
            captchaCountdown = 60
            Task {
                while captchaCountdown > 0 {
                    try? await Task.sleep(for: .seconds(1))
                    if captchaCountdown > 0 {
                        captchaCountdown -= 1
                    }
                }
            }
        } catch {
            authMessage = error.localizedDescription
        }
        isSendingCaptcha = false
    }

    private func performPhoneLogin() async {
        let phone = phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = captchaCode.trimmingCharacters(in: .whitespacesAndNewlines)
        isLoggingIn = true
        authMessage = nil
        do {
            try await ncmService.loginWithCellphone(phone: phone, captcha: code)
            if player.isPlayingTrial || player.statusMessage != nil {
                player.retryCurrentSong(using: ncmService)
            }
        } catch {
            authMessage = error.localizedDescription
        }
        isLoggingIn = false
    }

    private func performCookieLogin() async {
        isLoggingIn = true
        authMessage = nil
        do {
            try await ncmService.loginWithCookieString(cookieInput)
            cookieInput = ""
            if player.isPlayingTrial || player.statusMessage != nil {
                player.retryCurrentSong(using: ncmService)
            }
        } catch {
            authMessage = error.localizedDescription
        }
        isLoggingIn = false
    }

    private func handleJSFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let err):
            cacheNotice = "JS 文件导入失败：\(err.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let script = try String(contentsOf: url, encoding: .utf8)
                let fallbackName = url.deletingPathExtension().lastPathComponent
                ncmService.addJSScriptSource(name: fallbackName, script: script)
                cacheNotice = "已导入音源「\(fallbackName)」"
                if player.isPlayingTrial || player.statusMessage != nil {
                    player.retryCurrentSong(using: ncmService)
                }
            } catch {
                cacheNotice = "读取脚本失败：\(error.localizedDescription)"
            }
        }
    }

    private func generateQRImage(from text: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

#Preview {
    AccountAndUnblockSheet()
        .environment(NCMService())
        .environment(AudioPlayerManager())
}
