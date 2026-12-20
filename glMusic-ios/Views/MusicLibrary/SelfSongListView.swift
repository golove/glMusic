//
//  SelfSongListView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftData
import SwiftUI

struct SelfSongListView: View {
    var pageInsets: EdgeInsets = EdgeInsets(top: 158, leading: 0, bottom: 112, trailing: 0)

    @Environment(\.modelContext) private var modelContext
    @Environment(NCMService.self) private var ncmService

    @State private var createdPlaylists: [NCMPlaylist] = []
    @State private var subscribedPlaylists: [NCMPlaylist] = []
    @State private var isLoadingSubscribed = false
    @State private var subscribedLoadFailed = false

    @Query(sort: \CustomPlaylist.updatedAt, order: .reverse) private var customPlaylists: [CustomPlaylist]
    @Query(sort: \SavedOnlinePlaylist.savedAt, order: .reverse) private var savedOnlinePlaylists: [SavedOnlinePlaylist]

    @State private var showCreateSheet = false
    @State private var newName = ""
    @State private var newSummary = ""

    @State private var renamingPlaylist: CustomPlaylist?
    @State private var renameText = ""

    private var orderedCustomPlaylists: [CustomPlaylist] {
        let favs = customPlaylists.filter(\.isFavorites)
        let others = customPlaylists.filter { !$0.isFavorites }
        return favs + others
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: pageInsets.top)

                LazyVStack(alignment: .leading, spacing: 22) {
                    customPlaylistsSection

                    savedOnlineSection

                }
                .padding(.vertical, 12)

                Color.clear.frame(height: pageInsets.bottom)
            }
        }
        .background(Color.clear)
        .contentMargins(.top, pageInsets.top, for: .scrollIndicators)
        .contentMargins(.bottom, pageInsets.bottom, for: .scrollIndicators)
        .ignoresSafeArea(.all, edges: [.top, .bottom])
        .sheet(isPresented: $showCreateSheet) {
            createPlaylistSheet
        }
        .alert("重命名歌单", isPresented: Binding(
            get: { renamingPlaylist != nil },
            set: { if !$0 { renamingPlaylist = nil } }
        )) {
            TextField("歌单名称", text: $renameText)
            Button("取消", role: .cancel) { renamingPlaylist = nil }
            Button("保存") {
                if let playlist = renamingPlaylist {
                    let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        playlist.name = trimmed
                        playlist.updatedAt = .now
                        try? modelContext.save()
                    }
                }
                renamingPlaylist = nil
            }
        }
        .task {
            LibraryDefaults.ensureFavoritesPlaylist(in: modelContext)
            await loadSubscribedPlaylists()
        }
        .refreshable {
            await loadSubscribedPlaylists()
        }
    }

    // MARK: - Sections

    private var customPlaylistsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderView(
                title: "自建歌单",
                subtitle: "共 \(orderedCustomPlaylists.count + createdPlaylists.count) 个歌单",
                actionTitle: "新建歌单",
                actionIcon: "plus"
            ) {
                newName = ""
                newSummary = ""
                showCreateSheet = true
            }
            .padding(.horizontal, 16)

            LazyVStack(spacing: 10) {
                ForEach(orderedCustomPlaylists) { playlist in
                    NavigationLink {
                        CustomPlaylistDetailView(playlist: playlist)
                    } label: {
                        CustomPlaylistRowCard(playlist: playlist)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if !playlist.isFavorites {
                            Button {
                                renameText = playlist.name
                                renamingPlaylist = playlist
                            } label: {
                                Label("重命名", systemImage: "pencil")
                            }

                            Button(role: .destructive) {
                                modelContext.delete(playlist)
                                try? modelContext.save()
                            } label: {
                                Label("删除歌单", systemImage: "trash")
                            }
                        }
                    }
                }

                ForEach(createdPlaylists) { playlist in
                    remotePlaylistRow(playlist)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private func remotePlaylistRow(_ playlist: NCMPlaylist) -> some View {
                NavigationLink {
                    PlaylistDetailView(
                        playlistId: playlist.id,
                        initialTitle: playlist.name,
                        initialCoverURL: playlist.coverLargeURL
                    )
                } label: {
                    HStack(spacing: 12) {
                        ArtworkImage(url: playlist.coverURL, cornerRadius: 10, placeholderIcon: "music.note.list")
                            .frame(width: 58, height: 58)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(playlist.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            HStack(spacing: 6) {
                                if playlist.trackCount > 0 {
                                    Text("\(playlist.trackCount) 首")
                                }
                                if let creator = playlist.creatorName, !creator.isEmpty {
                                    Text("by \(creator)")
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

    private func loadSubscribedPlaylists() async {
        guard ncmService.isLoggedIn else { return }
        isLoadingSubscribed = true
        defer { isLoadingSubscribed = false }
        do {
            let result = try await ncmService.fetchUserPlaylists()
            createdPlaylists = result.created
            subscribedPlaylists = result.subscribed
            subscribedLoadFailed = false
        } catch {
            subscribedLoadFailed = true
        }
    }

    private var savedOnlineSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderView(
                title: "本地收藏",
                subtitle: "共 \(savedOnlinePlaylists.count + subscribedPlaylists.count) 个歌单"
            )
            .padding(.horizontal, 16)

            if isLoadingSubscribed && subscribedPlaylists.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在同步网易云收藏歌单...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
            } else if subscribedLoadFailed && subscribedPlaylists.isEmpty {
                Text("网易云收藏同步失败，下拉重试")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }

            LazyVStack(spacing: 10) {
                ForEach(savedOnlinePlaylists) { saved in
                    NavigationLink {
                        PlaylistDetailView(
                            playlistId: saved.playlistId,
                            initialTitle: saved.name,
                            initialCoverURL: saved.coverLargeURL
                        )
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkImage(url: saved.coverURL, cornerRadius: 10, placeholderIcon: "music.note.list")
                                .frame(width: 58, height: 58)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(saved.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                HStack(spacing: 6) {
                                    if saved.trackCount > 0 {
                                        Text("\(saved.trackCount) 首")
                                    }
                                    if !saved.creatorName.isEmpty {
                                        Text("by \(saved.creatorName)")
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
                    .contextMenu {
                        Button(role: .destructive) {
                            modelContext.delete(saved)
                            try? modelContext.save()
                        } label: {
                            Label("取消收藏", systemImage: "heart.slash")
                        }
                    }
                }
                ForEach(subscribedPlaylists) { playlist in
                    remotePlaylistRow(playlist)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var createPlaylistSheet: some View {
        NavigationStack {
            Form {
                Section("歌单信息") {
                    TextField("歌单名称（必填）", text: $newName)
                    TextField("简介描述（可选）", text: $newSummary, axis: .vertical)
                        .lineLimit(3...5)
                }
                .frostedListRowBackground()
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("新建自建歌单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { showCreateSheet = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("创建") {
                        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        let playlist = CustomPlaylist(
                            name: trimmed,
                            summary: newSummary.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        modelContext.insert(playlist)
                        try? modelContext.save()
                        showCreateSheet = false
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationBackground(.ultraThinMaterial)
    }
}

// MARK: - Row Card

private struct CustomPlaylistRowCard: View {
    let playlist: CustomPlaylist

    @Environment(\.colorScheme) private var colorScheme
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                if playlist.coverURL != nil {
                    ArtworkImage(url: playlist.coverURL, cornerRadius: 12)
                        .frame(width: 60, height: 60)
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: playlist.isFavorites
                                    ? [accent, .pink]
                                    : [.indigo, .purple],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 60, height: 60)
                        .overlay {
                            Image(systemName: playlist.isFavorites ? "heart.fill" : "music.note.list")
                                .font(.title3)
                                .foregroundStyle(.white)
                        }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(playlist.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text("\(playlist.songs.count) 首歌曲")
                    if !playlist.summary.isEmpty {
                        Text("· \(playlist.summary)")
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(10)
        .frostedBackground(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Custom Playlist Detail

struct CustomPlaylistDetailView: View {
    @Bindable var playlist: CustomPlaylist

    @Environment(\.modelContext) private var modelContext
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player

    @State private var showEditAlert = false
    @State private var editName = ""

    private var ncmSongs: [NCMSong] {
        playlist.sortedSongs.map { $0.toNCMSong() }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                headerCard
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                if ncmSongs.isEmpty {
                    ContentUnavailableView(
                        "歌单还是空的",
                        systemImage: "music.note",
                        description: Text("在「发现」或「搜索」中点击歌曲右侧的 + 按钮即可添加到此歌单")
                    )
                    .padding(.top, 36)
                } else {
                    SectionHeaderView(
                        title: "曲目列表",
                        actionTitle: "播放全部",
                        actionIcon: "play.fill"
                    ) {
                        player.playAll(ncmSongs, using: ncmService)
                    }
                    .padding(.horizontal, 16)

                    LazyVStack(spacing: 0) {
                        ForEach(Array(playlist.sortedSongs.enumerated()), id: \.element.id) { index, savedSong in
                            let song = savedSong.toNCMSong()
                            SongRowView(
                                song: song,
                                rank: index + 1,
                                showArtwork: true,
                                isCurrent: player.currentSong?.id == song.id,
                                isPlaying: player.isPlaying
                            ) {
                                player.play(song: song, in: ncmSongs, using: ncmService)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .contextMenu {
                                Button {
                                    player.play(song: song, in: ncmSongs, using: ncmService)
                                } label: {
                                    Label("播放", systemImage: "play.fill")
                                }

                                Button(role: .destructive) {
                                    removeSong(savedSong)
                                } label: {
                                    Label("从歌单移除", systemImage: "minus.circle")
                                }
                            }

                            if index < playlist.sortedSongs.count - 1 {
                                Divider()
                                    .padding(.leading, 96)
                            }
                        }
                    }
                    .frostedBackground(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 24)
        }
        .background { AppPageBackground() }
        .withBottomProgressiveBlur()
        .navigationTitle(playlist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !playlist.isFavorites {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("重命名") {
                        editName = playlist.name
                        showEditAlert = true
                    }
                }
            }
        }
        .alert("重命名歌单", isPresented: $showEditAlert) {
            TextField("歌单名称", text: $editName)
            Button("取消", role: .cancel) {}
            Button("保存") {
                let trimmed = editName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    playlist.name = trimmed
                    playlist.updatedAt = .now
                    try? modelContext.save()
                }
            }
        }
    }

    private var headerCard: some View {
        HStack(spacing: 14) {
            if playlist.coverURL != nil {
                ArtworkImage(url: playlist.coverURL, cornerRadius: 14)
                    .frame(width: 96, height: 96)
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: playlist.isFavorites ? [.pink, .red] : [.indigo, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 96, height: 96)
                    .overlay {
                        Image(systemName: playlist.isFavorites ? "heart.fill" : "music.note.list")
                            .font(.largeTitle)
                            .foregroundStyle(.white)
                    }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(playlist.name)
                    .font(.headline)
                    .lineLimit(2)

                Text("\(playlist.songs.count) 首歌曲")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if !playlist.summary.isEmpty {
                    Text(playlist.summary)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .frostedBackground(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func removeSong(_ savedSong: SavedPlaylistSong) {
        modelContext.delete(savedSong)
        playlist.updatedAt = .now
        try? modelContext.save()
    }
}

#Preview {
    NavigationStack {
        SelfSongListView()
    }
    .modelContainer(for: [LocalTrack.self, CustomPlaylist.self, SavedPlaylistSong.self, SavedOnlinePlaylist.self, SavedAlbum.self], inMemory: true)
    .environment(NCMService())
    .environment(AudioPlayerManager())
    .environment(AppRouter())
}
