//
//  MusicListView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import NeteaseCloudMusicAPI
import SwiftUI

struct MusicListView: View {
    enum PlaylistSortMode: String, CaseIterable, Identifiable {
        case hot = "最热"
        case new = "最新"
        case highquality = "精品"
        var id: String { rawValue }
    }

    var pageInsets: EdgeInsets = EdgeInsets(top: 158, leading: 0, bottom: 112, trailing: 0)

    @Environment(\.colorScheme) private var colorScheme
    @Environment(NCMService.self) private var ncmService
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    @State private var selectedCategory: String = "全部"
    @State private var sortMode: PlaylistSortMode = .hot

    @State private var hotTags: [NCMPlaylistCategory] = []
    @State private var categoryGroupTitles: [Int: String] = [:]
    @State private var allCategories: [NCMPlaylistCategory] = []
    @State private var showCategorySheet = false

    @State private var playlistsByKey: [String: [NCMPlaylist]] = [:]
    @State private var hasMoreByKey: [String: Bool] = [:]
    @State private var highqualityLasttimeByKey: [String: Int] = [:]

    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String?

    private var currentCacheKey: String {
        "\(selectedCategory)-\(sortMode.rawValue)"
    }

    private var playlists: [NCMPlaylist] {
        playlistsByKey[currentCacheKey] ?? []
    }

    private var hasMore: Bool {
        hasMoreByKey[currentCacheKey] ?? false
    }

    private var sortModeIndex: Int {
        PlaylistSortMode.allCases.firstIndex(of: sortMode) ?? 0
    }

    private func switchSortMode(by delta: Int) {
        let cases = PlaylistSortMode.allCases
        let next = sortModeIndex + delta
        guard cases.indices.contains(next) else { return }
        sortMode = cases[next]
    }

    private let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: pageInsets.top)

                LazyVStack(alignment: .leading, spacing: 14) {
                    categoryBar
                    sortHeader

                    LazyVStack(alignment: .leading, spacing: 14) {
                        if isLoading && playlists.isEmpty {
                            DiscoverLoadingView(message: "正在加载「\(selectedCategory)」歌单...")
                        } else if let errorMessage, playlists.isEmpty {
                            DiscoverErrorView(message: errorMessage) {
                                Task { await loadPlaylists(reset: true, force: true) }
                            }
                        } else if playlists.isEmpty {
                            ContentUnavailableView("暂无歌单", systemImage: "music.note.list")
                                .padding(.top, 40)
                        } else {
                            LazyVGrid(columns: columns, spacing: 16) {
                                ForEach(playlists) { playlist in
                                    NavigationLink {
                                        PlaylistDetailView(
                                            playlistId: playlist.id,
                                            initialTitle: playlist.name,
                                            initialCoverURL: playlist.coverLargeURL
                                        )
                                    } label: {
                                        PlaylistCardView(
                                            playlist: playlist,
                                            subtitle: playlist.creatorName.map { "by \($0)" } ?? playlist.copywriter
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)

                            if hasMore {
                                Button {
                                    Task { await loadPlaylists(reset: false, force: false) }
                                } label: {
                                    HStack(spacing: 8) {
                                        if isLoadingMore {
                                            ProgressView().controlSize(.small)
                                        }
                                        Text(isLoadingMore ? "加载中..." : "加载更多歌单")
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
                    .frame(maxWidth: .infinity, minHeight: 380, alignment: .top)
                    .contentShape(Rectangle())
                    .horizontalSwipeSwitch(
                        canSwipePrevious: sortModeIndex > 0,
                        canSwipeNext: sortModeIndex < PlaylistSortMode.allCases.count - 1,
                        onSwipePrevious: {
                            switchSortMode(by: -1)
                        },
                        onSwipeNext: {
                            switchSortMode(by: 1)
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
            await loadPlaylists(reset: true, force: true)
        }
        .task {
            if hotTags.isEmpty {
                await loadTags()
            }
        }
        .task(id: currentCacheKey) {
            await loadPlaylists(reset: true, force: false)
        }
        .sheet(isPresented: $showCategorySheet) {
            CategoryPickerSheet(
                selectedCategory: $selectedCategory,
                groupTitles: categoryGroupTitles,
                categories: allCategories
            )
        }
    }

    // MARK: - Subviews

    private var categoryBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    categoryChip("全部")
                    ForEach(hotTags) { tag in
                        categoryChip(tag.name)
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 4)
            }

            Button {
                showCategorySheet = true
                if allCategories.isEmpty {
                    Task { await loadAllCategories() }
                }
            } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(9)
                    .frostedBackground(in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 16)
        }
    }

    private func categoryChip(_ title: String) -> some View {
        let isSelected = selectedCategory == title
        return Button {
            selectedCategory = title
        } label: {
            Text(title)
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
    }

    private var sortHeader: some View {
        HStack {
            Text(selectedCategory == "全部" ? "全部歌单" : selectedCategory)
                .font(.title3.bold())

            Spacer()

            Picker("排序方式", selection: $sortMode) {
                ForEach(PlaylistSortMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 185)
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Data Loading

    private func loadTags() async {
        if let tags = try? await ncmService.fetchHotPlaylistTags(), !tags.isEmpty {
            hotTags = tags
        }
    }

    private func loadAllCategories() async {
        if let result = try? await ncmService.fetchPlaylistCatlist() {
            categoryGroupTitles = result.categories
            allCategories = result.sub
        }
    }

    private func loadPlaylists(reset: Bool, force: Bool) async {
        let key = currentCacheKey
        let category = selectedCategory
        let mode = sortMode

        if reset {
            if !force && !(playlistsByKey[key]?.isEmpty ?? true) {
                errorMessage = nil
                isLoading = false
                return
            }
            isLoading = true
            isLoadingMore = false
            errorMessage = nil
            if force {
                highqualityLasttimeByKey[key] = 0
            }
        } else {
            guard !isLoadingMore else { return }
            isLoadingMore = true
        }

        let existingList = reset ? [] : (playlistsByKey[key] ?? [])
        let currentOffset = existingList.count

        do {
            let fetched: [NCMPlaylist]
            let more: Bool

            if mode == .highquality {
                let res = try await ncmService.fetchHighqualityPlaylists(
                    cat: category,
                    limit: 30,
                    lasttime: reset ? 0 : (highqualityLasttimeByKey[key] ?? 0)
                )
                if Task.isCancelled { return }
                fetched = res.playlists
                more = res.more
                highqualityLasttimeByKey[key] = res.lasttime
            } else {
                let order: ListOrder = (mode == .new) ? .new : .hot
                let res = try await ncmService.fetchTopPlaylists(
                    cat: category,
                    order: order,
                    limit: 30,
                    offset: currentOffset
                )
                if Task.isCancelled { return }
                fetched = res.playlists
                more = res.more
            }

            if reset {
                playlistsByKey[key] = fetched
            } else {
                var merged = existingList
                let existingIds = Set(merged.map(\.id))
                let uniqueNew = fetched.filter { !existingIds.contains($0.id) }
                merged.append(contentsOf: uniqueNew)
                playlistsByKey[key] = merged
            }
            hasMoreByKey[key] = more && !fetched.isEmpty
        } catch {
            if !Task.isCancelled && reset && (playlistsByKey[key]?.isEmpty ?? true) {
                errorMessage = error.localizedDescription
            }
        }

        if !Task.isCancelled {
            isLoading = false
            isLoadingMore = false
        }
    }
}

// MARK: - Category Picker Sheet

private struct CategoryPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }
    @Binding var selectedCategory: String
    let groupTitles: [Int: String]
    let categories: [NCMPlaylistCategory]

    private var groupedKeys: [Int] {
        let keys = Set(categories.map(\.category))
        return keys.sorted()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Button {
                        selectedCategory = "全部"
                        dismiss()
                    } label: {
                        Text("全部歌单")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(
                                selectedCategory == "全部"
                                    ? AnyShapeStyle(accent)
                                    : AnyShapeStyle(.ultraThinMaterial),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                            .foregroundStyle(selectedCategory == "全部" ? .white : .primary)
                    }
                    .buttonStyle(.plain)

                    if categories.isEmpty {
                        ProgressView("正在加载全部分类...")
                            .frame(maxWidth: .infinity, minHeight: 140)
                    } else {
                        ForEach(groupedKeys, id: \.self) { groupKey in
                            let items = categories.filter { $0.category == groupKey }
                            VStack(alignment: .leading, spacing: 10) {
                                Text(groupTitles[groupKey] ?? "其他")
                                    .font(.headline)

                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: 84), spacing: 10)],
                                    spacing: 10
                                ) {
                                    ForEach(items) { item in
                                        let isSelected = selectedCategory == item.name
                                        Button {
                                            selectedCategory = item.name
                                            dismiss()
                                        } label: {
                                            HStack(spacing: 4) {
                                                if item.isHot {
                                                    Image(systemName: "flame.fill")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(isSelected ? .white : .red)
                                                }
                                                Text(item.name)
                                                    .font(.caption.weight(isSelected ? .semibold : .regular))
                                                    .lineLimit(1)
                                            }
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .padding(.horizontal, 6)
                                            .background(
                                                isSelected
                                                    ? AnyShapeStyle(accent)
                                                    : AnyShapeStyle(.ultraThinMaterial),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                            .foregroundStyle(isSelected ? .white : .primary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background { AppPageBackground() }
            .navigationTitle("选择歌单分类")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        MusicListView()
    }
    .environment(NCMService())
}
