//
//  NewSongsView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import NeteaseCloudMusicAPI
import SwiftUI

struct NewSongsView: View {
    enum SubMode: String, CaseIterable, Identifiable {
        case songs = "新歌速递"
        case albums = "新碟上架"
        var id: String { rawValue }
    }

    enum AreaFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case zh = "华语"
        case ea = "欧美"
        case kr = "韩国"
        case jp = "日本"

        var id: String { rawValue }

        var topSongType: TopSongType {
            switch self {
            case .all: return .all
            case .zh: return .zh
            case .ea: return .ea
            case .kr: return .kr
            case .jp: return .ja
            }
        }

        var albumArea: AlbumListArea {
            switch self {
            case .all: return .all
            case .zh: return .zh
            case .ea: return .ea
            case .kr: return .kr
            case .jp: return .jp
            }
        }
    }

    var pageInsets: EdgeInsets = EdgeInsets(top: 158, leading: 0, bottom: 112, trailing: 0)

    @Environment(\.colorScheme) private var colorScheme
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    @State private var mode: SubMode = .songs
    @State private var selectedArea: AreaFilter = .all

    @State private var songsByArea: [AreaFilter: [NCMSong]] = [:]
    @State private var albumsByArea: [AreaFilter: [NCMAlbum]] = [:]
    @State private var albumHasMore: [AreaFilter: Bool] = [:]

    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String?

    // 切换分类时先保留上一份列表，避免整页被加载页替换造成闪烁
    @State private var lastShownSongs: [NCMSong] = []
    @State private var lastShownSongsArea: AreaFilter = .all
    @State private var lastShownAlbums: [NCMAlbum] = []
    @State private var prefetchingKeys: Set<String> = []

    private var modeIndex: Int {
        SubMode.allCases.firstIndex(of: mode) ?? 0
    }

    private func switchMode(by delta: Int) {
        let cases = SubMode.allCases
        let next = modeIndex + delta
        guard cases.indices.contains(next) else { return }
        mode = cases[next]
    }

    private var currentSongs: [NCMSong] {
        songsByArea[selectedArea] ?? []
    }

    private var currentAlbums: [NCMAlbum] {
        albumsByArea[selectedArea] ?? []
    }

    private var isSwitchingSongs: Bool {
        isLoading && currentSongs.isEmpty && !lastShownSongs.isEmpty
    }

    private var displayedSongs: [NCMSong] {
        currentSongs.isEmpty && isLoading ? lastShownSongs : currentSongs
    }

    private var displayedSongsArea: AreaFilter {
        currentSongs.isEmpty && isLoading ? lastShownSongsArea : selectedArea
    }

    private var isSwitchingAlbums: Bool {
        isLoading && currentAlbums.isEmpty && !lastShownAlbums.isEmpty
    }

    private var displayedAlbums: [NCMAlbum] {
        currentAlbums.isEmpty && isLoading ? lastShownAlbums : currentAlbums
    }

    private let albumColumns = [
        GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: pageInsets.top)

                LazyVStack(alignment: .leading, spacing: 14) {
                    controlsHeader

                    LazyVStack(alignment: .leading, spacing: 14) {
                        if mode == .songs {
                            songsContent
                        } else {
                            albumsContent
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 380, alignment: .top)
                    .contentShape(Rectangle())
                    .horizontalSwipeSwitch(
                        canSwipePrevious: modeIndex > 0,
                        canSwipeNext: modeIndex < SubMode.allCases.count - 1,
                        onSwipePrevious: {
                            switchMode(by: -1)
                        },
                        onSwipeNext: {
                            switchMode(by: 1)
                        }
                    )
                }
                .padding(.vertical, 12)

                Color.clear.frame(height: pageInsets.bottom)
            }
        }
        .background(Color.clear)
        .contentMargins(.top, pageInsets.top, for: .scrollIndicators)
        .contentMargins(.bottom, pageInsets.bottom, for: .scrollIndicators)
        .ignoresSafeArea(.all, edges: [.top, .bottom])
        .refreshable {
            await loadCurrent(force: true)
        }
        .task(id: "\(mode.rawValue)-\(selectedArea.rawValue)") {
            await loadCurrent(force: false)
        }
        .onChange(of: currentSongs.map(\.id)) { _, _ in
            if !currentSongs.isEmpty {
                lastShownSongs = currentSongs
                lastShownSongsArea = selectedArea
            }
        }
        .onChange(of: currentAlbums.map(\.id)) { _, _ in
            if !currentAlbums.isEmpty {
                lastShownAlbums = currentAlbums
            }
        }
    }

    // MARK: - Controls

    private var controlsHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("内容类型", selection: $mode) {
                ForEach(SubMode.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AreaFilter.allCases) { area in
                        let isSelected = selectedArea == area
                        Button {
                            selectedArea = area
                        } label: {
                            Text(area.rawValue)
                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? accent : Color.primary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(
                                    isSelected
                                        ? AnyShapeStyle(accent.opacity(0.14))
                                        : AnyShapeStyle(.ultraThinMaterial),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(isSelected ? accent.opacity(0.28) : Color.clear, lineWidth: 0.8)
                                )
                        }
                        .buttonStyle(.plain)
                        .animation(.easeInOut(duration: 0.2), value: selectedArea)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var songsContent: some View {
        if isLoading && displayedSongs.isEmpty {
            DiscoverLoadingView(message: "正在加载\(selectedArea.rawValue)新歌...")
        } else if let errorMessage, displayedSongs.isEmpty {
            DiscoverErrorView(message: errorMessage) {
                Task { await loadCurrent(force: true) }
            }
        } else if displayedSongs.isEmpty {
            ContentUnavailableView("暂无新歌", systemImage: "music.note")
                .padding(.top, 40)
        } else {
            SectionHeaderView(
                title: "\(displayedSongsArea.rawValue)新歌",
                subtitle: "共 \(displayedSongs.count) 首精选新曲",
                actionTitle: "播放全部",
                actionIcon: "play.fill"
            ) {
                player.playAll(displayedSongs, using: ncmService)
            }
            .padding(.horizontal, 16)

            LazyVStack(spacing: 0) {
                ForEach(Array(displayedSongs.enumerated()), id: \.element.id) { index, song in
                    SongRowView(
                        song: song,
                        rank: index + 1,
                        showArtwork: true,
                        isCurrent: player.currentSong?.id == song.id,
                        isPlaying: player.isPlaying
                    ) {
                        player.play(song: song, in: displayedSongs, using: ncmService)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)

                    if index < displayedSongs.count - 1 {
                        Divider()
                            .padding(.leading, 96)
                    }
                }
            }
            .frostedBackground(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16)
            .opacity(isSwitchingSongs ? 0.55 : 1)
            .animation(.easeOut(duration: 0.15), value: isSwitchingSongs)
        }
    }

    @ViewBuilder
    private var albumsContent: some View {
        if isLoading && displayedAlbums.isEmpty {
            DiscoverLoadingView(message: "正在加载\(selectedArea.rawValue)新碟...")
        } else if let errorMessage, displayedAlbums.isEmpty {
            DiscoverErrorView(message: errorMessage) {
                Task { await loadCurrent(force: true) }
            }
        } else if displayedAlbums.isEmpty {
            ContentUnavailableView("暂无新碟", systemImage: "opticaldisc")
                .padding(.top, 40)
        } else {
            LazyVGrid(columns: albumColumns, spacing: 16) {
                ForEach(displayedAlbums) { album in
                    NavigationLink {
                        AlbumDetailView(
                            albumId: album.id,
                            initialTitle: album.name,
                            initialCoverURL: album.coverLargeURL
                        )
                    } label: {
                        AlbumCardView(album: album)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .opacity(isSwitchingAlbums ? 0.55 : 1)
            .animation(.easeOut(duration: 0.15), value: isSwitchingAlbums)

            if !isSwitchingAlbums && albumHasMore[selectedArea] == true {
                Button {
                    Task { await loadMoreAlbums() }
                } label: {
                    HStack(spacing: 8) {
                        if isLoadingMore {
                            ProgressView().controlSize(.small)
                        }
                        Text(isLoadingMore ? "加载中..." : "加载更多新碟")
                            .font(.subheadline.weight(.medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .frostedBackground(in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isLoadingMore)
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Data Loading

    private func loadCurrent(force: Bool) async {
        // 捕获本次请求的目标，快速连切时旧请求的结果不回写当前页状态
        let requestMode = mode
        let requestArea = selectedArea
        errorMessage = nil
        switch requestMode {
        case .songs:
            if !force && !(songsByArea[requestArea]?.isEmpty ?? true) {
                prefetchOtherAreas(mode: requestMode)
                return
            }
            isLoading = true
            do {
                let songs = try await ncmService.fetchTopSongs(type: requestArea.topSongType)
                songsByArea[requestArea] = songs
            } catch {
                if Task.isCancelled { return }
                if mode == requestMode && selectedArea == requestArea {
                    errorMessage = error.localizedDescription
                }
            }
            if mode == requestMode && selectedArea == requestArea {
                isLoading = false
            }
            prefetchOtherAreas(mode: requestMode)

        case .albums:
            if !force && !(albumsByArea[requestArea]?.isEmpty ?? true) {
                prefetchOtherAreas(mode: requestMode)
                return
            }
            isLoading = true
            do {
                let result = try await ncmService.fetchNewAlbums(area: requestArea.albumArea, limit: 30, offset: 0)
                albumsByArea[requestArea] = result.albums
                albumHasMore[requestArea] = result.albums.count < result.total
            } catch {
                if Task.isCancelled { return }
                if mode == requestMode && selectedArea == requestArea {
                    errorMessage = error.localizedDescription
                }
            }
            if mode == requestMode && selectedArea == requestArea {
                isLoading = false
            }
            prefetchOtherAreas(mode: requestMode)
        }
    }

    /// 后台预取其他分类，切换标签时直接命中缓存，不再闪加载页
    private func prefetchOtherAreas(mode: SubMode) {
        Task {
            for area in AreaFilter.allCases {
                let key = "\(mode.rawValue)-\(area.rawValue)"
                guard !prefetchingKeys.contains(key) else { continue }
                switch mode {
                case .songs:
                    guard songsByArea[area]?.isEmpty ?? true else { continue }
                    prefetchingKeys.insert(key)
                    if let songs = try? await ncmService.fetchTopSongs(type: area.topSongType) {
                        songsByArea[area] = songs
                    }
                    prefetchingKeys.remove(key)
                case .albums:
                    guard albumsByArea[area]?.isEmpty ?? true else { continue }
                    prefetchingKeys.insert(key)
                    if let result = try? await ncmService.fetchNewAlbums(area: area.albumArea, limit: 30, offset: 0) {
                        albumsByArea[area] = result.albums
                        albumHasMore[area] = result.albums.count < result.total
                    }
                    prefetchingKeys.remove(key)
                }
            }
        }
    }

    private func loadMoreAlbums() async {
        guard !isLoadingMore else { return }
        let requestArea = selectedArea
        isLoadingMore = true
        let offset = albumsByArea[requestArea]?.count ?? 0
        do {
            let result = try await ncmService.fetchNewAlbums(area: requestArea.albumArea, limit: 30, offset: offset)
            var existing = albumsByArea[requestArea] ?? []
            let existingIds = Set(existing.map(\.id))
            let newItems = result.albums.filter { !existingIds.contains($0.id) }
            existing.append(contentsOf: newItems)
            albumsByArea[requestArea] = existing
            albumHasMore[requestArea] = !newItems.isEmpty && existing.count < result.total
        } catch {
            if selectedArea == requestArea {
                errorMessage = error.localizedDescription
            }
        }
        isLoadingMore = false
    }
}

#Preview {
    NavigationStack {
        NewSongsView()
    }
    .environment(NCMService())
    .environment(AudioPlayerManager())
}
