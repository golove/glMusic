//
//  SearchView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftUI
import UIKit

struct SearchView: View {
    enum SearchScope: String, CaseIterable, Identifiable {
        case songs = "单曲"
        case playlists = "歌单"
        case albums = "专辑"
        case artists = "歌手"

        var id: String { rawValue }
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player
    @Environment(AppRouter.self) private var router
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    @AppStorage("ncm_search_history") private var historyStorage: String = ""

    @State private var query: String = ""
    @State private var submittedQuery: String = ""
    @State private var searchPrompt: String = "搜索歌曲、歌手、歌单、专辑"
    @State private var defaultSearchKeyword: String = ""
    @State private var scope: SearchScope = .songs

    @State private var hotSearches: [NCMHotSearchItem] = []
    @State private var suggestions: [NCMSearchSuggestion] = []

    @State private var songResults: [NCMSong] = []
    @State private var playlistResults: [NCMPlaylist] = []
    @State private var albumResults: [NCMAlbum] = []
    @State private var artistResults: [NCMArtist] = []
    @State private var hasMoreByScope: [SearchScope: Bool] = [:]

    @State private var isLoadingHot = false
    @State private var loadingScopes: Set<SearchScope> = []
    @State private var loadingMoreScopes: Set<SearchScope> = []
    @State private var errorByScope: [SearchScope: String] = [:]
    @State private var searchTasksByScope: [SearchScope: Task<Void, Never>] = [:]

    private var searchHistory: [String] {
        guard !historyStorage.isEmpty else { return [] }
        return historyStorage.components(separatedBy: "\u{1F}").filter { !$0.isEmpty }
    }

    private var isShowingSuggestions: Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != submittedQuery
    }

    private var isShowingResults: Bool {
        !submittedQuery.isEmpty && !isShowingSuggestions
    }

    var body: some View {
        @Bindable var router = router

        NavigationStack(path: $router.searchPath) {
            Group {
                if isShowingSuggestions {
                    suggestionsView
                } else if isShowingResults {
                    resultsView
                } else {
                    discoveryHomeView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { AppPageBackground() }
            .background {
                SearchBarReturnKeyConfigurator(enablesEmptySearch: !defaultSearchKeyword.isEmpty)
                    .frame(width: 0, height: 0)
            }
            .withBottomProgressiveBlur()
            .navigationTitle("搜索")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: searchPrompt
            )
            .onSubmit(of: .search) {
                let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty, !defaultSearchKeyword.isEmpty {
                    triggerSearch(defaultSearchKeyword)
                } else {
                    triggerSearch(query)
                }
            }
            .onChange(of: query) { _, newValue in
                let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    submittedQuery = ""
                    suggestions = []
                    clearResults()
                }
            }
            .onChange(of: scope) { _, newScope in
                if !submittedQuery.isEmpty && isScopeEmpty(newScope) && !loadingScopes.contains(newScope) {
                    startSearchTask(for: newScope, reset: true)
                }
            }
            .task(id: query) {
                await loadSuggestionsIfNeeded()
            }
            .task {
                await loadInitialData()
            }
            .withAppRouteDestinations()
        }
    }

    // MARK: - Discovery Home (History + Hot Search)

    private var discoveryHomeView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                if !defaultSearchKeyword.isEmpty {
                    DefaultSearchActionRow(prompt: searchPrompt, accent: accent) {
                        triggerSearch(defaultSearchKeyword)
                    }
                }

                if !searchHistory.isEmpty {
                    historySection
                }

                hotSearchSection
            }
            .padding(.vertical, 12)
        }
        .refreshable {
            await loadHotSearches(force: true)
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("搜索历史")
                    .font(.headline)
                Spacer()
                Button {
                    withAnimation {
                        historyStorage = ""
                    }
                } label: {
                    Label("清空", systemImage: "trash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(searchHistory, id: \.self) { term in
                        HStack(spacing: 6) {
                            Button {
                                triggerSearch(term)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "clock")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text(term)
                                        .font(.subheadline)
                                }
                            }
                            .buttonStyle(.plain)

                            Button {
                                removeHistory(term)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("删除历史记录 \(term)")
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .frostedBackground(in: Capsule())
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var hotSearchSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderView(title: "热搜榜", subtitle: "大家都在搜的好音乐")
                .padding(.horizontal, 16)

            if isLoadingHot && hotSearches.isEmpty {
                DiscoverLoadingView(message: "正在获取热搜榜...")
            } else if hotSearches.isEmpty {
                ContentUnavailableView("暂无热搜数据", systemImage: "flame")
                    .padding(.top, 24)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(hotSearches.enumerated()), id: \.element.id) { index, item in
                        Button {
                            triggerSearch(item.searchWord)
                        } label: {
                            HStack(spacing: 12) {
                                Text("\(item.rank)")
                                    .font(.subheadline.bold().monospacedDigit())
                                    .foregroundStyle(item.rank <= 3 ? accent : Color.secondary)
                                    .frame(width: 26, alignment: .center)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.searchWord)
                                            .font(.subheadline.weight(item.rank <= 3 ? .semibold : .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        if item.isHot {
                                            Text("HOT")
                                                .font(.system(size: 9, weight: .heavy))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(accent, in: Capsule())
                                        } else if item.isUp {
                                            Text("UP")
                                                .font(.system(size: 9, weight: .heavy))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(.orange, in: Capsule())
                                        }
                                    }

                                    if !item.content.isEmpty {
                                        Text(item.content)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer(minLength: 8)

                                if item.score > 0 {
                                    Text(NCMFormatters.formatCount(item.score))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < hotSearches.count - 1 {
                            Divider()
                                .padding(.leading, 52)
                        }
                    }
                }
                .frostedBackground(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Live Suggestions

    private var suggestionsView: some View {
        List {
            Button {
                triggerSearch(query)
            } label: {
                Label("搜索 “\(query.trimmingCharacters(in: .whitespacesAndNewlines))”", systemImage: "magnifyingglass")
                    .foregroundStyle(accent)
                    .font(.subheadline.weight(.semibold))
            }
            .frostedListRowBackground()

            ForEach(suggestions) { item in
                Button {
                    triggerSearch(item.keyword)
                } label: {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(item.keyword)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(item.category)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .frostedBackground(in: Capsule())
                    }
                }
            .frostedListRowBackground()
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    // MARK: - Search Results

    private var scopeIndexBinding: Binding<Int> {
        Binding(
            get: { SearchScope.allCases.firstIndex(of: scope) ?? 0 },
            set: { newIndex in
                let cases = SearchScope.allCases
                if cases.indices.contains(newIndex) {
                    scope = cases[newIndex]
                }
            }
        )
    }

    private var resultsView: some View {
        GeometryReader { proxy in
            let pickerBlockHeight: CGFloat = 52
            let topBarHeight = max(proxy.frame(in: .global).minY, proxy.safeAreaInsets.top)

            ZStack(alignment: .top) {
                SwipeableTabPager(
                    pageCount: SearchScope.allCases.count,
                    selection: scopeIndexBinding,
                    pageWidth: proxy.size.width,
                    pageHeight: proxy.size.height
                ) { index in
                    scopeResultsPage(
                        for: SearchScope.allCases[index],
                        topPadding: pickerBlockHeight
                    )
                }

                ProgressiveEdgeBlur(edge: .top, tintOpacity: 0.48)
                    .frame(width: proxy.size.width, height: topBarHeight + pickerBlockHeight + 28)
                    .offset(y: -topBarHeight)
                    .allowsHitTesting(false)

                Picker("搜索类型", selection: $scope) {
                    ForEach(SearchScope.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 10)
            }
        }
    }

    private func scopeResultsPage(
        for itemScope: SearchScope,
        topPadding: CGFloat
    ) -> some View {
        let isEmpty = isScopeEmpty(itemScope)
        let isScopeLoading = loadingScopes.contains(itemScope)
        let isScopeLoadingMore = loadingMoreScopes.contains(itemScope)
        let scopeError = errorByScope[itemScope]

        return ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: topPadding)

                LazyVStack(alignment: .leading, spacing: 12) {
                    if isScopeLoading && isEmpty {
                        DiscoverLoadingView(message: "正在搜索“\(submittedQuery)”...")
                    } else if let scopeError, isEmpty {
                        DiscoverErrorView(message: scopeError) {
                            startSearchTask(for: itemScope, reset: true)
                        }
                    } else if isEmpty {
                        ContentUnavailableView(
                            "未找到相关\(itemScope.rawValue)",
                            systemImage: "magnifyingglass",
                            description: Text("换个关键词试试看")
                        )
                        .padding(.top, 48)
                    } else {
                        scopeResultsContent(for: itemScope)

                        if hasMoreByScope[itemScope] == true {
                            Button {
                                startSearchTask(for: itemScope, reset: false)
                            } label: {
                                HStack(spacing: 8) {
                                    if isScopeLoadingMore {
                                        ProgressView().controlSize(.small)
                                    }
                                    Text(isScopeLoadingMore ? "加载中..." : "加载更多")
                                        .font(.subheadline.weight(.medium))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .frostedBackground(in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(isScopeLoadingMore)
                            .padding(.horizontal, 16)
                        }
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
        }
        .background(Color.clear)
        .contentMargins(.top, topPadding, for: .scrollIndicators)
        .refreshable {
            await performSearch(for: itemScope, reset: true)
        }
    }

    private func isScopeEmpty(_ itemScope: SearchScope) -> Bool {
        switch itemScope {
        case .songs: return songResults.isEmpty
        case .playlists: return playlistResults.isEmpty
        case .albums: return albumResults.isEmpty
        case .artists: return artistResults.isEmpty
        }
    }

    @ViewBuilder
    private func scopeResultsContent(for itemScope: SearchScope) -> some View {
        switch itemScope {
        case .songs:
            SectionHeaderView(
                title: "单曲结果",
                actionTitle: "播放全部",
                actionIcon: "play.fill"
            ) {
                player.playAll(songResults, using: ncmService)
            }
            .padding(.horizontal, 16)

            LazyVStack(spacing: 0) {
                ForEach(Array(songResults.enumerated()), id: \.element.id) { index, song in
                    SongRowView(
                        song: song,
                        showArtwork: true,
                        isCurrent: player.currentSong?.id == song.id,
                        isPlaying: player.isPlaying
                    ) {
                        player.play(song: song, in: songResults, using: ncmService)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)

                    if index < songResults.count - 1 {
                        Divider()
                            .padding(.leading, 72)
                    }
                }
            }
            .frostedBackground(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16)

        case .playlists:
            LazyVStack(spacing: 10) {
                ForEach(playlistResults) { playlist in
                    NavigationLink {
                        PlaylistDetailView(
                            playlistId: playlist.id,
                            initialTitle: playlist.name,
                            initialCoverURL: playlist.coverLargeURL
                        )
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkImage(url: playlist.coverURL, cornerRadius: 10, placeholderIcon: "music.note.list")
                                .frame(width: 60, height: 60)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(playlist.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)

                                HStack(spacing: 6) {
                                    if playlist.trackCount > 0 {
                                        Text("\(playlist.trackCount) 首")
                                    }
                                    if let creator = playlist.creatorName, !creator.isEmpty {
                                        Text("by \(creator)")
                                    }
                                    if playlist.playCount > 0 {
                                        Text("· 播放 \(NCMFormatters.formatCount(playlist.playCount))")
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(10)
                        .frostedBackground(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

        case .albums:
            LazyVStack(spacing: 10) {
                ForEach(albumResults) { album in
                    NavigationLink {
                        AlbumDetailView(
                            albumId: album.id,
                            initialTitle: album.name,
                            initialCoverURL: album.coverLargeURL
                        )
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkImage(url: album.coverURL, cornerRadius: 10, placeholderIcon: "opticaldisc")
                                .frame(width: 60, height: 60)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(album.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(album.artistName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                if !album.publishDateText.isEmpty || album.size > 0 {
                                    HStack(spacing: 6) {
                                        if !album.publishDateText.isEmpty {
                                            Text(album.publishDateText)
                                        }
                                        if album.size > 0 {
                                            Text("· \(album.size) 首")
                                        }
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                }
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(10)
                        .frostedBackground(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

        case .artists:
            LazyVStack(spacing: 10) {
                ForEach(artistResults) { artist in
                    NavigationLink {
                        ArtistDetailView(
                            artistId: artist.id,
                            initialName: artist.name,
                            initialAvatarURL: artist.avatarURL
                        )
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkImage(url: artist.avatarURL, cornerRadius: 28, placeholderIcon: "person.fill")
                                .frame(width: 56, height: 56)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(artist.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if !artist.aliasText.isEmpty {
                                    Text(artist.aliasText)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                if artist.albumSize > 0 || artist.musicSize > 0 {
                                    HStack(spacing: 8) {
                                        if artist.musicSize > 0 {
                                            Text("单曲 \(artist.musicSize)")
                                        }
                                        if artist.albumSize > 0 {
                                            Text("专辑 \(artist.albumSize)")
                                        }
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                }
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .frame(height: 64)
                        .padding(10)
                        .frostedBackground(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Actions & Data Loading

    private func loadInitialData() async {
        async let promptTask: () = loadDefaultPrompt()
        async let hotTask: () = loadHotSearches(force: false)
        _ = await (promptTask, hotTask)
    }

    private func loadDefaultPrompt() async {
        if let result = try? await ncmService.fetchSearchDefault(), !result.showKeyword.isEmpty {
            searchPrompt = result.showKeyword
            defaultSearchKeyword = result.realKeyword
        }
    }

    private func loadHotSearches(force: Bool) async {
        if !force && !hotSearches.isEmpty { return }
        isLoadingHot = true
        if let items = try? await ncmService.fetchHotSearch() {
            hotSearches = items
        }
        isLoadingHot = false
    }

    private func loadSuggestionsIfNeeded() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != submittedQuery else {
            suggestions = []
            return
        }
        try? await Task.sleep(for: .milliseconds(280))
        if Task.isCancelled { return }
        if let items = try? await ncmService.fetchSearchSuggestions(keywords: trimmed) {
            if !Task.isCancelled {
                suggestions = items
            }
        }
    }

    private func triggerSearch(_ rawKeyword: String) {
        let keyword = rawKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        query = keyword
        submittedQuery = keyword
        suggestions = []
        recordHistory(keyword)
        clearResults()
        startSearchTask(for: scope, reset: true)
    }

    private func startSearchTask(for targetScope: SearchScope, reset: Bool) {
        searchTasksByScope[targetScope]?.cancel()
        searchTasksByScope[targetScope] = Task {
            await performSearch(for: targetScope, reset: reset)
        }
    }

    private func clearResults() {
        for task in searchTasksByScope.values {
            task.cancel()
        }
        searchTasksByScope = [:]
        songResults = []
        playlistResults = []
        albumResults = []
        artistResults = []
        hasMoreByScope = [:]
        errorByScope = [:]
        loadingScopes = []
        loadingMoreScopes = []
    }

    private func recordHistory(_ keyword: String) {
        var items = searchHistory.filter { $0 != keyword }
        items.insert(keyword, at: 0)
        if items.count > 12 {
            items = Array(items.prefix(12))
        }
        historyStorage = items.joined(separator: "\u{1F}")
    }

    private func removeHistory(_ keyword: String) {
        let updated = searchHistory.filter { $0 != keyword }
        withAnimation {
            historyStorage = updated.joined(separator: "\u{1F}")
        }
    }

    private func performSearch(for targetScope: SearchScope, reset: Bool) async {
        let keyword = submittedQuery
        guard !keyword.isEmpty else { return }

        if reset {
            loadingScopes.insert(targetScope)
            errorByScope[targetScope] = nil
        } else {
            guard !loadingMoreScopes.contains(targetScope) else { return }
            loadingMoreScopes.insert(targetScope)
        }

        do {
            switch targetScope {
            case .songs:
                let offset = reset ? 0 : songResults.count
                let res = try await ncmService.searchSongs(keywords: keyword, limit: 30, offset: offset)
                if Task.isCancelled || submittedQuery != keyword { return }
                if reset {
                    songResults = res.songs
                } else {
                    let existing = Set(songResults.map(\.id))
                    songResults.append(contentsOf: res.songs.filter { !existing.contains($0.id) })
                }
                hasMoreByScope[.songs] = res.hasMore

            case .playlists:
                let offset = reset ? 0 : playlistResults.count
                let res = try await ncmService.searchPlaylists(keywords: keyword, limit: 30, offset: offset)
                if Task.isCancelled || submittedQuery != keyword { return }
                if reset {
                    playlistResults = res.playlists
                } else {
                    let existing = Set(playlistResults.map(\.id))
                    playlistResults.append(contentsOf: res.playlists.filter { !existing.contains($0.id) })
                }
                hasMoreByScope[.playlists] = res.hasMore

            case .albums:
                let offset = reset ? 0 : albumResults.count
                let res = try await ncmService.searchAlbums(keywords: keyword, limit: 30, offset: offset)
                if Task.isCancelled || submittedQuery != keyword { return }
                if reset {
                    albumResults = res.albums
                } else {
                    let existing = Set(albumResults.map(\.id))
                    albumResults.append(contentsOf: res.albums.filter { !existing.contains($0.id) })
                }
                hasMoreByScope[.albums] = res.hasMore

            case .artists:
                let offset = reset ? 0 : artistResults.count
                let res = try await ncmService.searchArtists(keywords: keyword, limit: 30, offset: offset)
                if Task.isCancelled || submittedQuery != keyword { return }
                if reset {
                    artistResults = res.artists
                } else {
                    let existing = Set(artistResults.map(\.id))
                    artistResults.append(contentsOf: res.artists.filter { !existing.contains($0.id) })
                }
                hasMoreByScope[.artists] = res.hasMore
            }
        } catch {
            if !Task.isCancelled && reset {
                errorByScope[targetScope] = error.localizedDescription
            }
        }

        if !Task.isCancelled {
            loadingScopes.remove(targetScope)
            loadingMoreScopes.remove(targetScope)
        }
    }
}

private struct DefaultSearchActionRow: View {
    let prompt: String
    let accent: Color
    let onSearch: () -> Void

    @Environment(\.isSearching) private var isSearching

    var body: some View {
        if isSearching {
            Button(action: onSearch) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                    Text("搜索 “\(prompt)”")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "arrow.up.left")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frostedBackground(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct SearchBarReturnKeyConfigurator: UIViewControllerRepresentable {
    let enablesEmptySearch: Bool

    func makeUIViewController(context: Context) -> HelperViewController {
        let controller = HelperViewController()
        controller.enablesEmptySearch = enablesEmptySearch
        return controller
    }

    func updateUIViewController(_ uiViewController: HelperViewController, context: Context) {
        guard uiViewController.enablesEmptySearch != enablesEmptySearch else { return }
        uiViewController.enablesEmptySearch = enablesEmptySearch
        DispatchQueue.main.async { [weak uiViewController] in
            uiViewController?.applyIfPossible()
        }
    }

    final class HelperViewController: UIViewController {
        var enablesEmptySearch: Bool = false

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            DispatchQueue.main.async { [weak self] in
                self?.applyIfPossible()
            }
        }

        func applyIfPossible() {
            var current: UIViewController? = self
            var foundSearchBar: UISearchBar?

            while let vc = current {
                if let searchBar = vc.navigationItem.searchController?.searchBar {
                    foundSearchBar = searchBar
                    break
                }
                if let searchBar = vc.navigationController?.topViewController?.navigationItem.searchController?.searchBar {
                    foundSearchBar = searchBar
                    break
                }
                current = vc.parent
            }

            guard let searchBar = foundSearchBar else { return }
            let shouldEnableAutomatically = !enablesEmptySearch
            if searchBar.enablesReturnKeyAutomatically != shouldEnableAutomatically {
                searchBar.enablesReturnKeyAutomatically = shouldEnableAutomatically
            }
            if searchBar.searchTextField.enablesReturnKeyAutomatically != shouldEnableAutomatically {
                searchBar.searchTextField.enablesReturnKeyAutomatically = shouldEnableAutomatically
            }
        }
    }
}

#Preview {
    SearchView()
        .environment(NCMService())
        .environment(AudioPlayerManager())
        .environment(AppRouter())
}
