//
//  AudioSourceSettingsView.swift
//  glMusic
//
//  Created by go love on 12/14/26.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import NeteaseCloudMusicAPI

/// 原生毛玻璃背景（SwiftUI Material 在 sheet 上不透出，用 NSVisualEffectView）
private struct SheetVisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct AudioSourceSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager
    @State private var sourceManager = AudioSourceManager.shared
    @State private var healthObserver = AudioSourceHealthObserver.shared

    @State private var showAddCustomSheet = false
    @State private var customSourceType: CustomSourceKindOption = .customHTTP
    @State private var customName = ""
    @State private var customURL = ""
    @State private var customTemplate = ""

    @State private var showAddSubscriptionSheet = false
    @State private var subscriptionName = ""
    @State private var subscriptionURL = ""
    @State private var isSubmittingSubscription = false
    @State private var isRefreshingAllSubscriptions = false
    @State private var refreshingSubscriptionId: UUID?

    @State private var errorMessage: String?
    @State private var statusMessage: String?
    @State private var cacheSizeText: String = "..."
    @State private var isClearingCache = false

    private enum CustomSourceKindOption: String, CaseIterable, Identifiable {
        case customHTTP = "自定义 HTTP API"
        case serverMatch = "后端解灰 (match)"
        case serverNcmget = "后端解灰 (ncmget)"

        var id: String { rawValue }

        var placeholderURL: String {
            switch self {
            case .customHTTP: return "https://example.com/api.php"
            case .serverMatch, .serverNcmget: return "http://127.0.0.1:3000"
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection

            Divider()

            autoUnblockToggleCard

            sourcesListSection

            subscriptionsSection

            cacheSection

            if let errorMessage {
                feedbackBanner(text: errorMessage, isError: true)
            } else if let statusMessage {
                feedbackBanner(text: statusMessage, isError: false)
            }

            footerButtons
        }
        .padding(20)
        .frame(width: 600, height: 640)
        .background { SheetVisualEffectBackground().ignoresSafeArea() }
        .task {
            await refreshCacheSize()
        }
        .sheet(isPresented: $showAddCustomSheet) {
            addCustomSourceSheet
        }
        .sheet(isPresented: $showAddSubscriptionSheet) {
            addSubscriptionSheet
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(themeManager.accentColor.opacity(0.14))
                    .frame(width: 38, height: 38)
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(themeManager.accentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("音源与试听设置".localized)
                    .font(.system(size: 16, weight: .bold))
                Text("当歌曲受限仅返回 30s 试听时，按顺序尝试已启用音源，连续失败自动短期熔断跳过".localized)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
    }

    // MARK: - Toggle Card

    private var autoUnblockToggleCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("自动换源匹配".localized)
                    .font(.system(size: 13, weight: .semibold))
                Text("检测到 VIP 试听或空链接时自动按歌名、歌手与 ID 匹配可用音源".localized)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $sourceManager.autoUnblockEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(themeManager.accentColor)
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Sources List

    private var sourcesListSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("音源优先级队列".localized)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()

                Button {
                    Task {
                        await healthObserver.probeAll(sourceManager.sources)
                    }
                } label: {
                    if healthObserver.isProbingAll {
                        HStack(spacing: 4) {
                            ProgressView().controlSize(.mini)
                            Text("检测中".localized)
                        }
                        .font(.system(size: 11.5, weight: .medium))
                    } else {
                        Label("检测全部".localized, systemImage: "stethoscope")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(healthObserver.isProbingAll || sourceManager.sources.isEmpty)

                Button {
                    importJSScriptFile()
                } label: {
                    Label("导入 JS".localized, systemImage: "doc.badge.plus")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    customName = ""
                    customURL = ""
                    customTemplate = ""
                    customSourceType = .customHTTP
                    errorMessage = nil
                    showAddCustomSheet = true
                } label: {
                    Label("添加服务".localized, systemImage: "link.badge.plus")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(Array(sourceManager.sources.enumerated()), id: \.element.id) { index, source in
                        sourceRow(source, index: index, total: sourceManager.sources.count)
                    }
                }
                .padding(2)
            }
            .frame(maxHeight: .infinity)
            .padding(8)
            .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func sourceRow(_ source: UnblockSourceConfig, index: Int, total: Int) -> some View {
        let health = healthObserver.record(for: source.id)

        return HStack(spacing: 10) {
            Text("#\(index + 1)")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(source.displayName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(source.isEnabled ? .primary : .secondary)
                        .lineLimit(1)

                    Text(source.typeBadge)
                        .font(.system(size: 9.5, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(themeManager.accentColor.opacity(0.14), in: Capsule())
                        .foregroundStyle(themeManager.accentColor)

                    if source.isFromSubscription {
                        Text("订阅".localized)
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.blue.opacity(0.14), in: Capsule())
                            .foregroundStyle(.blue)
                    }

                    healthBadge(for: health)
                }

                Text(source.detailDescription)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                Task { await healthObserver.probeSingle(source) }
            } label: {
                if case .checking = health.status {
                    ProgressView().controlSize(.mini).frame(width: 20, height: 20)
                } else {
                    Image(systemName: "bolt.horizontal.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                }
            }
            .buttonStyle(.plain)
            .help("测试此音源连通性".localized)

            HStack(spacing: 2) {
                Button {
                    sourceManager.moveSources(fromOffsets: IndexSet(integer: index), toOffset: index - 1)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .disabled(index == 0)
                .opacity(index == 0 ? 0.3 : 0.8)
                .help("上移优先级".localized)

                Button {
                    sourceManager.moveSources(fromOffsets: IndexSet(integer: index), toOffset: index + 2)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .disabled(index >= total - 1)
                .opacity(index >= total - 1 ? 0.3 : 0.8)
                .help("下移优先级".localized)
            }

            Toggle("", isOn: Binding(
                get: { source.isEnabled },
                set: { _ in sourceManager.toggleSource(id: source.id) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
            .tint(themeManager.accentColor)

            if !source.isBuiltIn {
                Button(role: .destructive) {
                    sourceManager.removeSource(id: source.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                        .foregroundStyle(.red.opacity(0.8))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("移除此音源".localized)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.background.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func healthBadge(for record: AudioSourceHealthRecord) -> some View {
        switch record.status {
        case .unknown:
            EmptyView()
        case .checking:
            HStack(spacing: 3) {
                Circle().fill(.secondary).frame(width: 6, height: 6)
                Text("测速中".localized)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
            }
        case .healthy(let latencyMs):
            HStack(spacing: 3) {
                Circle().fill(latencyMs < 500 ? Color.green : Color.orange).frame(width: 6, height: 6)
                Text("\(latencyMs)ms")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(latencyMs < 500 ? .green : .orange)
            }
        case .degraded(let reason):
            HStack(spacing: 3) {
                Circle().fill(.orange).frame(width: 6, height: 6)
                Text(record.isInCooldown() ? "熔断 \(record.remainingCooldownSeconds())s" : reason)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            }
        case .unreachable(let reason):
            HStack(spacing: 3) {
                Circle().fill(.red).frame(width: 6, height: 6)
                Text(record.isInCooldown() ? "熔断 \(record.remainingCooldownSeconds())s" : reason)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.red)
                    .lineLimit(1)
            }
        }
    }

    // MARK: - Subscriptions Section

    private var subscriptionsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("远程音源订阅".localized)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()

                if !sourceManager.subscriptions.isEmpty {
                    Button {
                        Task { await refreshAllSubscriptions() }
                    } label: {
                        if isRefreshingAllSubscriptions {
                            ProgressView().controlSize(.mini)
                        } else {
                            Label("刷新全部".localized, systemImage: "arrow.clockwise")
                                .font(.system(size: 11, weight: .medium))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isRefreshingAllSubscriptions)
                }

                Button {
                    subscriptionName = ""
                    subscriptionURL = ""
                    errorMessage = nil
                    showAddSubscriptionSheet = true
                } label: {
                    Label("添加订阅".localized, systemImage: "dot.radiowaves.up.forward")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if sourceManager.subscriptions.isEmpty {
                Text("支持订阅远程 JSON 清单，刷新时仅更新订阅源并保留个人本地配置".localized)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 8))
            } else {
                VStack(spacing: 5) {
                    ForEach(sourceManager.subscriptions) { sub in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 6) {
                                    Text(sub.name)
                                        .font(.system(size: 12, weight: .semibold))
                                        .lineLimit(1)
                                    Text("\(sub.sourceCount) 个音源")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                Text(sub.lastError ?? sub.url)
                                    .font(.system(size: 10))
                                    .foregroundStyle(sub.lastError != nil ? .red : .secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button {
                                Task { await refreshSingleSubscription(id: sub.id, name: sub.name) }
                            } label: {
                                if refreshingSubscriptionId == sub.id {
                                    ProgressView().controlSize(.mini).frame(width: 20, height: 20)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 11))
                                        .frame(width: 20, height: 20)
                                }
                            }
                            .buttonStyle(.plain)
                            .help("刷新此订阅".localized)

                            Button(role: .destructive) {
                                sourceManager.removeSubscription(id: sub.id)
                                statusMessage = "已移除订阅「\(sub.name)」及其音源"
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.red.opacity(0.8))
                                    .frame(width: 20, height: 20)
                            }
                            .buttonStyle(.plain)
                            .help("删除订阅".localized)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.background.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(6)
                .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    // MARK: - Cache Section

    private var cacheSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("在线流媒体缓存：%@".localized(with: cacheSizeText))
                    .font(.system(size: 12.5, weight: .medium))
                Text("若之前播放曾缓存过 30s 试听片段，登录 VIP 或更换音源后建议清理一次".localized)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task { await clearStreamingCache() }
            } label: {
                if isClearingCache {
                    ProgressView().controlSize(.small)
                } else {
                    Text("清空音频缓存".localized)
                        .font(.system(size: 11.5, weight: .medium))
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(isClearingCache)
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Footer

    private var footerButtons: some View {
        HStack {
            Button("恢复默认".localized) {
                sourceManager.resetToDefault()
                AudioSourceHealthTracker.shared.resetAll()
                errorMessage = nil
                statusMessage = "已恢复默认音源配置".localized
            }
            .buttonStyle(.bordered)

            Spacer()

            Button("完成".localized) {
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .tint(themeManager.accentColor)
        }
    }

    private func feedbackBanner(text: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(isError ? .orange : .green)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            (isError ? Color.orange : Color.green).opacity(0.12),
            in: RoundedRectangle(cornerRadius: 8)
        )
    }

    // MARK: - Add Custom Source Sub-sheet

    private var addCustomSourceSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("添加自定义音源".localized)
                .font(.system(size: 15, weight: .bold))

            Picker("接口类型".localized, selection: $customSourceType) {
                ForEach(CustomSourceKindOption.allCases) { option in
                    Text(option.rawValue.localized).tag(option)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 4) {
                Text("显示名称".localized)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("例如：自建音源".localized, text: $customName)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("服务地址 (HTTP / HTTPS)".localized)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(customSourceType.placeholderURL, text: $customURL)
                    .textFieldStyle(.roundedBorder)
            }

            if customSourceType == .customHTTP,
               AudioSourceManager.isScriptURL(customURL),
               !AudioSourceManager.isHTTPS(customURL),
               !AudioSourceManager.isLoopback(customURL) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .foregroundStyle(.orange)
                    Text("远程 JS 脚本建议使用 HTTPS 地址，避免传输过程中被篡改".localized)
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                }
            }

            if customSourceType == .customHTTP {
                VStack(alignment: .leading, spacing: 4) {
                    Text("URL 模板（可选，支持 {baseURL} {id} {quality} {br}）".localized)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField("{baseURL}?types=url&id={id}&br={quality}", text: $customTemplate)
                        .textFieldStyle(.roundedBorder)
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("取消".localized) {
                    errorMessage = nil
                    showAddCustomSheet = false
                }
                Button("添加".localized) {
                    submitCustomSource()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(themeManager.accentColor)
                .disabled(customURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
        .background { SheetVisualEffectBackground().ignoresSafeArea() }
    }

    // MARK: - Add Subscription Sub-sheet

    private var addSubscriptionSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("添加远程音源订阅".localized)
                .font(.system(size: 15, weight: .bold))

            Text("指向包含 sources 数组的 JSON 清单，刷新时仅更新该订阅条目，不影响手动添加的音源。".localized)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 4) {
                Text("订阅名称（可选）".localized)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("例如：自维护音源清单".localized, text: $subscriptionName)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("订阅 JSON 地址".localized)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("https://example.com/sources.json", text: $subscriptionURL)
                    .textFieldStyle(.roundedBorder)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("取消".localized) {
                    errorMessage = nil
                    showAddSubscriptionSheet = false
                }
                Button {
                    Task { await submitSubscription() }
                } label: {
                    if isSubmittingSubscription {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("订阅并同步".localized)
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(themeManager.accentColor)
                .disabled(isSubmittingSubscription || subscriptionURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 500)
        .background { SheetVisualEffectBackground().ignoresSafeArea() }
    }

    // MARK: - Actions

    private func importJSScriptFile() {
        let panel = NSOpenPanel()
        panel.title = "选择 JS 音源脚本".localized
        panel.message = "支持洛雪插件格式 (globalThis.lx) 或简单 getUrl(id, quality) 脚本".localized
        panel.prompt = "导入".localized
        panel.allowsMultipleSelection = false
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        if let jsType = UTType(filenameExtension: "js") {
            panel.allowedContentTypes = [jsType]
        }

        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    let added = try await sourceManager.addJSScript(from: url)
                    errorMessage = nil
                    statusMessage = "已导入音源「%@」，并置于最高优先级".localized(with: added.displayName)
                } catch {
                    statusMessage = nil
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func submitCustomSource() {
        if customSourceType == .customHTTP, AudioSourceManager.isScriptURL(customURL) {
            let name = customName
            let urlString = customURL
            Task { @MainActor in
                do {
                    let added = try await sourceManager.addJSScript(fromRemote: urlString, name: name)
                    errorMessage = nil
                    statusMessage = "已导入音源「%@」，并置于最高优先级".localized(with: added.displayName)
                    showAddCustomSheet = false
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            return
        }
        do {
            let added: UnblockSourceConfig
            switch customSourceType {
            case .customHTTP:
                added = try sourceManager.addCustomHTTP(
                    name: customName,
                    baseURL: customURL,
                    urlTemplate: customTemplate
                )
            case .serverMatch:
                added = try sourceManager.addServerBackend(
                    name: customName,
                    serverUrl: customURL,
                    mode: .match
                )
            case .serverNcmget:
                added = try sourceManager.addServerBackend(
                    name: customName,
                    serverUrl: customURL,
                    mode: .ncmget
                )
            }
            errorMessage = nil
            statusMessage = "已添加音源「%@」".localized(with: added.displayName)
            showAddCustomSheet = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func submitSubscription() async {
        isSubmittingSubscription = true
        defer { isSubmittingSubscription = false }
        do {
            let sub = try await sourceManager.addSubscription(name: subscriptionName, urlString: subscriptionURL)
            errorMessage = nil
            statusMessage = "已订阅「\(sub.name)」，同步了 \(sub.sourceCount) 个音源"
            showAddSubscriptionSheet = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refreshSingleSubscription(id: UUID, name: String) async {
        refreshingSubscriptionId = id
        defer { refreshingSubscriptionId = nil }
        do {
            let count = try await sourceManager.refreshSubscription(id: id)
            errorMessage = nil
            statusMessage = "已刷新「\(name)」，同步了 \(count) 个音源"
        } catch {
            statusMessage = nil
            errorMessage = error.localizedDescription
        }
    }

    private func refreshAllSubscriptions() async {
        isRefreshingAllSubscriptions = true
        defer { isRefreshingAllSubscriptions = false }
        let res = await sourceManager.refreshAllSubscriptions()
        if res.failed == 0 {
            errorMessage = nil
            statusMessage = "已成功刷新全部 \(res.succeeded) 个订阅"
        } else {
            statusMessage = nil
            errorMessage = "刷新完成：\(res.succeeded) 个成功，\(res.failed) 个失败"
        }
    }

    private func refreshCacheSize() async {
        cacheSizeText = await StreamingCacheManager.shared.currentCacheSizeFormatted()
    }

    private func clearStreamingCache() async {
        isClearingCache = true
        await StreamingCacheManager.shared.clearAll()
        await refreshCacheSize()
        isClearingCache = false
        statusMessage = "已清空在线音频缓存".localized
    }
}

#Preview {
    AudioSourceSettingsView()
        .environment(ThemeManager.shared)
}
