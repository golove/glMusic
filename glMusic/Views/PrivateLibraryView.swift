//
//  PrivateLibraryView.swift
//  glMusic
//
//  Created by go love on 12/28/26.
//

import SwiftUI
import AppKit

private struct PrivateSheetBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct PrivateLibraryView: View {
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    @State private var manager = PrivateLibraryManager.shared

    private enum BrowseTab: String, CaseIterable, Identifiable {
        case albums = "专辑"
        case artists = "歌手"
        case playlists = "歌单"
        case search = "搜索"
        var id: String { rawValue }
    }

    private enum DrillDownDestination: Equatable {
        case album(PrivateAlbum)
        case artist(PrivateArtist)
        case playlist(PrivatePlaylist)
    }

    @State private var selectedTab: BrowseTab = .albums
    @State private var drillDown: DrillDownDestination?
    @State private var detailTracks: [PrivateTrack] = []
    @State private var detailArtistAlbums: [PrivateAlbum] = []
    @State private var isLoadingDetail = false
    @State private var detailError: String?

    @State private var searchQuery = ""
    @State private var searchResult: PrivateSearchResult?
    @State private var isSearching = false

    @State private var showServerSheet = false
    @State private var editingServer: PrivateLibraryServerConfig?
    @State private var formName = ""
    @State private var formURL = ""
    @State private var formUsername = ""
    @State private var formPassword = ""
    @State private var isTestingConnection = false
    @State private var testFeedback: (message: String, isError: Bool)?

    private let albumColumns = [
        GridItem(.adaptive(minimum: 155, maximum: 190), spacing: 18)
    ]

    var body: some View {
        Group {
            if manager.servers.isEmpty {
                emptyOnboardingView
            } else if let destination = drillDown {
                detailContentView(destination)
            } else {
                connectedMainView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showServerSheet) {
            serverConfigSheet
        }
        .task(id: manager.activeServerId) {
            if manager.activeServer != nil && manager.albums.isEmpty && manager.playlists.isEmpty {
                await manager.refreshActiveLibrary()
            }
        }
    }

    // MARK: - Empty Onboarding

    private var emptyOnboardingView: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(themeManager.accentColor.opacity(0.14))
                    .frame(width: 72, height: 72)
                Image(systemName: "server.rack")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(themeManager.accentColor)
            }

            VStack(spacing: 6) {
                Text("连接你的私有音乐服务器".localized)
                    .font(.system(size: 20, weight: .bold))
                Text("支持 OpenSubsonic / Subsonic 协议（Navidrome、Airsonic、Gonic 等），无损直连播放并自动匹配歌词".localized)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            Button {
                openAddServerSheet()
            } label: {
                Label("连接服务器".localized, systemImage: "plus.circle.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(themeManager.accentColor)
        }
        .padding(40)
    }

    // MARK: - Connected Main View

    private var connectedMainView: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().opacity(0.35)

            if let err = manager.connectionError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(err)
                        .font(.system(size: 12))
                        .lineLimit(2)
                    Spacer()
                    Button("重试".localized) {
                        Task { await manager.refreshActiveLibrary() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(Color.orange.opacity(0.1))
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch selectedTab {
                    case .albums:
                        albumsTabContent
                    case .artists:
                        artistsTabContent
                    case .playlists:
                        playlistsTabContent
                    case .search:
                        searchTabContent
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 18)
                .padding(.bottom, 110)
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("私有曲库".localized)
                        .font(.system(size: 24, weight: .bold))

                    if let server = manager.activeServer {
                        Menu {
                            ForEach(manager.servers) { srv in
                                Button {
                                    manager.activeServerId = srv.id
                                    drillDown = nil
                                    Task { await manager.refreshActiveLibrary() }
                                } label: {
                                    if srv.id == server.id {
                                        Label(srv.name, systemImage: "checkmark")
                                    } else {
                                        Text(srv.name)
                                    }
                                }
                            }
                            Divider()
                            Button {
                                openEditServerSheet(server)
                            } label: {
                                Label("编辑当前服务器".localized, systemImage: "pencil")
                            }
                            Button {
                                openAddServerSheet()
                            } label: {
                                Label("添加新服务器".localized, systemImage: "plus")
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(manager.connectionError == nil ? Color.green : Color.orange)
                                    .frame(width: 7, height: 7)
                                Text(server.name)
                                    .font(.system(size: 12, weight: .medium))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.quaternary.opacity(0.6), in: Capsule())
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }

                if let info = manager.serverInfo {
                    Text("\(info.type ?? "Subsonic") \(info.serverVersion ?? info.version) · \(manager.albums.count) 张专辑 · \(manager.playlists.count) 个歌单")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Picker("", selection: $selectedTab) {
                ForEach(BrowseTab.allCases) { tab in
                    Text(tab.rawValue.localized).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 240)

            Button {
                Task { await manager.refreshActiveLibrary() }
            } label: {
                if manager.isLoading {
                    ProgressView().controlSize(.small).frame(width: 24, height: 24)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 24, height: 24)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("刷新私有曲库".localized)
        }
        .padding(.horizontal, 28)
        .padding(.top, 24)
        .padding(.bottom, 14)
    }

    // MARK: - Tabs Content

    private var albumsTabContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                ForEach(SubsonicAlbumListType.allCases) { listType in
                    Button {
                        Task { await manager.reloadAlbums(type: listType) }
                    } label: {
                        Text(listType.displayTitle.localized)
                            .font(.system(size: 12, weight: manager.albumListType == listType ? .semibold : .regular))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                manager.albumListType == listType
                                    ? themeManager.accentColor.opacity(0.18)
                                    : Color.primary.opacity(0.05),
                                in: Capsule()
                            )
                            .foregroundStyle(manager.albumListType == listType ? themeManager.accentColor : .primary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            if manager.albums.isEmpty && !manager.isLoading {
                emptySectionHint("暂无专辑数据")
            } else {
                LazyVGrid(columns: albumColumns, spacing: 20) {
                    ForEach(manager.albums) { album in
                        albumCard(album)
                    }
                }
            }
        }
    }

    private func albumCard(_ album: PrivateAlbum) -> some View {
        let coverURL = album.coverArtId.flatMap { manager.activeClient()?.coverArtURL(for: $0, size: 320)?.absoluteString }
        return Button {
            openAlbum(album)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                CachedAsyncCoverView(
                    urlString: coverURL,
                    placeholderIcon: "opticaldisc",
                    targetSize: 170,
                    cornerRadius: 10
                )
                .aspectRatio(1, contentMode: .fit)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)

                Text(album.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(album.year != nil ? "\(album.artist) · \(album.year!)" : album.artist)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var artistsTabContent: some View {
        Group {
            if manager.artists.isEmpty && !manager.isLoading {
                emptySectionHint("暂无歌手数据")
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180, maximum: 240), spacing: 12)], spacing: 10) {
                    ForEach(manager.artists) { artist in
                        Button {
                            openArtist(artist)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "music.mic")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(themeManager.accentColor)
                                    .frame(width: 34, height: 34)
                                    .background(themeManager.accentColor.opacity(0.12), in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(artist.name)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("\(artist.albumCount) 张专辑")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(10)
                            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var playlistsTabContent: some View {
        Group {
            if manager.playlists.isEmpty && !manager.isLoading {
                emptySectionHint("服务器上暂无歌单")
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(manager.playlists) { playlist in
                        let coverURL = playlist.coverArtId.flatMap { manager.activeClient()?.coverArtURL(for: $0, size: 120)?.absoluteString }
                        Button {
                            openPlaylist(playlist)
                        } label: {
                            HStack(spacing: 12) {
                                CachedAsyncCoverView(
                                    urlString: coverURL,
                                    placeholderIcon: "music.note.list",
                                    targetSize: 44,
                                    cornerRadius: 8
                                )
                                .frame(width: 44, height: 44)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(playlist.name)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("\(playlist.songCount) 首歌曲 · \(formatDuration(playlist.durationSec))")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(10)
                            .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 10))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var searchTabContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                TextField("搜索私有曲库中的歌曲、专辑或歌手...".localized, text: $searchQuery)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        Task { await performSearch() }
                    }
                Button {
                    Task { await performSearch() }
                } label: {
                    if isSearching {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("搜索".localized)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(themeManager.accentColor)
                .disabled(searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearching)
            }

            if let result = searchResult {
                if !result.songs.isEmpty {
                    Text("歌曲 (\(result.songs.count))")
                        .font(.system(size: 14, weight: .bold))
                    trackListView(result.songs)
                }
                if !result.albums.isEmpty {
                    Text("专辑 (\(result.albums.count))")
                        .font(.system(size: 14, weight: .bold))
                    LazyVGrid(columns: albumColumns, spacing: 18) {
                        ForEach(result.albums) { album in
                            albumCard(album)
                        }
                    }
                }
                if result.songs.isEmpty && result.albums.isEmpty && result.artists.isEmpty {
                    emptySectionHint("未找到匹配内容")
                }
            } else {
                emptySectionHint("输入关键词并按回车搜索你的私有服务器曲库")
            }
        }
    }

    // MARK: - Drill-Down Detail View

    private func detailContentView(_ destination: DrillDownDestination) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    drillDown = nil
                    detailTracks = []
                    detailArtistAlbums = []
                    detailError = nil
                } label: {
                    Label("返回".localized, systemImage: "chevron.left")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                switch destination {
                case .album(let album):
                    Text(album.name).font(.system(size: 18, weight: .bold)).lineLimit(1)
                    Text("· \(album.artist)").font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                case .artist(let artist):
                    Text(artist.name).font(.system(size: 18, weight: .bold)).lineLimit(1)
                case .playlist(let playlist):
                    Text(playlist.name).font(.system(size: 18, weight: .bold)).lineLimit(1)
                }

                Spacer()

                if !detailTracks.isEmpty {
                    Button {
                        playTracks(detailTracks, startAt: 0, shuffle: false)
                    } label: {
                        Label("播放全部".localized, systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(themeManager.accentColor)
                    .controlSize(.small)

                    Button {
                        playTracks(detailTracks, startAt: 0, shuffle: true)
                    } label: {
                        Label("随机播放".localized, systemImage: "shuffle")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)
            .padding(.bottom, 12)

            Divider().opacity(0.35)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if isLoadingDetail {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 160)
                    } else if let detailError {
                        emptySectionHint(detailError)
                    } else if case .artist = destination {
                        LazyVGrid(columns: albumColumns, spacing: 18) {
                            ForEach(detailArtistAlbums) { album in
                                albumCard(album)
                            }
                        }
                    } else {
                        trackListView(detailTracks)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 16)
                .padding(.bottom, 110)
            }
        }
    }

    private func trackListView(_ tracks: [PrivateTrack]) -> some View {
        LazyVStack(spacing: 4) {
            ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                Button {
                    playTracks(tracks, startAt: idx, shuffle: false)
                } label: {
                    HStack(spacing: 12) {
                        Text("\(track.trackNumber ?? (idx + 1))")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, alignment: .trailing)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text("\(track.artist) · \(track.album)")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        if let suffix = track.suffix?.uppercased(), !suffix.isEmpty {
                            Text(suffix)
                                .font(.system(size: 9.5, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(themeManager.accentColor.opacity(0.14), in: Capsule())
                                .foregroundStyle(themeManager.accentColor)
                        }

                        if let br = track.bitRateKbps, br > 0 {
                            Text("\(br) kbps")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 64, alignment: .trailing)
                        }

                        Text(formatDuration(track.durationSec))
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 46, alignment: .trailing)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.quaternary.opacity(0.24), in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func emptySectionHint(_ text: String) -> some View {
        Text(text.localized)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 140)
    }

    // MARK: - Server Config Sheet

    private var serverConfigSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(editingServer == nil ? "连接私有音乐服务器".localized : "编辑服务器配置".localized)
                .font(.system(size: 15.5, weight: .bold))

            Text("兼容 OpenSubsonic / Subsonic API（Navidrome、Airsonic、Gonic 等），密码将加密保存在系统钥匙串中。".localized)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 4) {
                Text("服务器名称".localized).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                TextField("例如：家里的 Navidrome".localized, text: $formName).textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("服务器地址 (HTTP / HTTPS)".localized).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                TextField("输入 Navidrome 或 Subsonic 服务地址（含端口）".localized, text: $formURL).textFieldStyle(.roundedBorder)
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("用户名".localized).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                    TextField("admin", text: $formUsername).textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(editingServer == nil ? "密码".localized : "密码（留空则保持不变）".localized)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    SecureField("••••••••", text: $formPassword).textFieldStyle(.roundedBorder)
                }
            }

            if let fb = testFeedback {
                HStack(spacing: 6) {
                    Image(systemName: fb.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(fb.isError ? .red : .green)
                    Text(fb.message)
                        .font(.system(size: 11.5))
                        .foregroundStyle(fb.isError ? .red : .green)
                }
            }

            HStack {
                if let existing = editingServer {
                    Button(role: .destructive) {
                        manager.removeServer(id: existing.id)
                        drillDown = nil
                        showServerSheet = false
                    } label: {
                        Text("删除服务器".localized)
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    Task { await testServerForm() }
                } label: {
                    if isTestingConnection {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("测试连接".localized)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isTestingConnection || formURL.isEmpty || formUsername.isEmpty)

                Spacer()

                Button("取消".localized) {
                    showServerSheet = false
                }
                Button("保存".localized) {
                    saveServerForm()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(themeManager.accentColor)
                .disabled(formURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          || formUsername.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 520)
        .background { PrivateSheetBackground().ignoresSafeArea() }
    }

    // MARK: - Actions

    private func openAddServerSheet() {
        editingServer = nil
        formName = ""
        formURL = ""
        formUsername = ""
        formPassword = ""
        testFeedback = nil
        showServerSheet = true
    }

    private func openEditServerSheet(_ server: PrivateLibraryServerConfig) {
        editingServer = server
        formName = server.name
        formURL = server.baseURL
        formUsername = server.username
        formPassword = ""
        testFeedback = nil
        showServerSheet = true
    }

    private func testServerForm() async {
        isTestingConnection = true
        defer { isTestingConnection = false }
        let effectivePassword: String
        if !formPassword.isEmpty {
            effectivePassword = formPassword
        } else if let existing = editingServer,
                  let saved = KeychainHelper.loadSecret(account: existing.keychainAccount) {
            effectivePassword = saved
        } else {
            testFeedback = ("请输入密码后再测试连接", true)
            return
        }
        do {
            let info = try await manager.testConnection(
                baseURL: formURL,
                username: formUsername,
                password: effectivePassword
            )
            testFeedback = ("连接成功：\(info.type ?? "Subsonic") \(info.serverVersion ?? info.version)", false)
        } catch {
            testFeedback = (error.localizedDescription, true)
        }
    }

    private func saveServerForm() {
        do {
            _ = try manager.saveServer(
                id: editingServer?.id,
                name: formName,
                baseURL: formURL,
                username: formUsername,
                password: formPassword
            )
            showServerSheet = false
            drillDown = nil
            Task { await manager.refreshActiveLibrary() }
        } catch {
            testFeedback = (error.localizedDescription, true)
        }
    }

    private func openAlbum(_ album: PrivateAlbum) {
        drillDown = .album(album)
        detailTracks = []
        detailError = nil
        guard let client = manager.activeClient() else { return }
        isLoadingDetail = true
        Task {
            defer { isLoadingDetail = false }
            do {
                let (_, songs) = try await client.fetchAlbumDetail(id: album.id)
                detailTracks = songs
            } catch {
                detailError = error.localizedDescription
            }
        }
    }

    private func openArtist(_ artist: PrivateArtist) {
        drillDown = .artist(artist)
        detailArtistAlbums = []
        detailError = nil
        guard let client = manager.activeClient() else { return }
        isLoadingDetail = true
        Task {
            defer { isLoadingDetail = false }
            do {
                let (_, albums) = try await client.fetchArtistDetail(id: artist.id)
                detailArtistAlbums = albums
            } catch {
                detailError = error.localizedDescription
            }
        }
    }

    private func openPlaylist(_ playlist: PrivatePlaylist) {
        drillDown = .playlist(playlist)
        detailTracks = []
        detailError = nil
        guard let client = manager.activeClient() else { return }
        isLoadingDetail = true
        Task {
            defer { isLoadingDetail = false }
            do {
                detailTracks = try await client.fetchPlaylistSongs(id: playlist.id)
            } catch {
                detailError = error.localizedDescription
            }
        }
    }

    private func performSearch() async {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let client = manager.activeClient() else { return }
        isSearching = true
        defer { isSearching = false }
        searchResult = try? await client.search(query: q)
    }

    private func playTracks(_ tracks: [PrivateTrack], startAt index: Int, shuffle: Bool) {
        guard let server = manager.activeServer, let client = manager.activeClient(), !tracks.isEmpty else { return }
        let apiSongs = tracks.map { manager.makeAPISong(from: $0, server: server, client: client) }
        if shuffle {
            let shuffled = apiSongs.shuffled()
            player.playAll(shuffled, from: 0)
        } else {
            player.playAll(apiSongs, from: index)
        }
    }

    private func formatDuration(_ seconds: Int) -> String {
        let total = max(0, seconds)
        let m = total / 60
        let s = total % 60
        return s < 10 ? "\(m):0\(s)" : "\(m):\(s)"
    }
}

#Preview {
    PrivateLibraryView()
        .environment(PlayerManager())
        .environment(ThemeManager.shared)
}
