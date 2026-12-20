//
//  LocalMusicView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct LocalMusicView: View {
    enum SortOption: String, CaseIterable, Identifiable {
        case recent = "最近添加"
        case title = "歌曲名"
        case artist = "歌手"

        var id: String { rawValue }
    }

    var pageInsets: EdgeInsets = EdgeInsets(top: 158, leading: 0, bottom: 112, trailing: 0)

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var modelContext
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?
    @Environment(SongDownloadManager.self) private var downloadManager: SongDownloadManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    @Query(sort: \LocalTrack.addedAt, order: .reverse) private var tracks: [LocalTrack]

    @State private var filterText = ""
    @State private var sortOption: SortOption = .recent
    @State private var showImporter = false
    @State private var isImporting = false
    @State private var importNotice: String?
    @State private var editingTrack: LocalTrack?

    private var filteredTracks: [LocalTrack] {
        let keyword = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matching = keyword.isEmpty
            ? tracks
            : tracks.filter {
                $0.title.lowercased().contains(keyword)
                    || $0.artist.lowercased().contains(keyword)
                    || $0.album.lowercased().contains(keyword)
            }

        switch sortOption {
        case .recent:
            return matching.sorted { $0.addedAt > $1.addedAt }
        case .title:
            return matching.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .artist:
            return matching.sorted { $0.artist.localizedStandardCompare($1.artist) == .orderedAscending }
        }
    }

    private var playableQueue: [NCMSong] {
        filteredTracks.map { $0.toPlayableSong() }
    }

    private var totalDurationText: String {
        let total = tracks.reduce(0.0) { $0 + $1.durationSeconds }
        let minutes = Int(total) / 60
        if minutes >= 60 {
            return "\(minutes / 60) 小时 \(minutes % 60) 分钟"
        }
        return "\(minutes) 分钟"
    }

    var body: some View {
        List {
            Section {
                summaryCard
                    .listRowInsets(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
                    .frostedListRowBackground()
            } header: {
                Color.clear
                    .frame(height: max(0, pageInsets.top - 16))
            }

            if let importNotice {
                Section {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(accent)
                        Text(importNotice)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            self.importNotice = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    .frostedListRowBackground()
                    }
                }
            }

            if tracks.isEmpty {
                Section {
                    emptyStateView
                        .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    filterAndSortBar
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                        .frostedListRowBackground()
                }

                if filteredTracks.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "未匹配到本地歌曲",
                            systemImage: "magnifyingglass",
                            description: Text("请尝试更换筛选关键词")
                        )
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                    }
                } else {
                    Section {
                        ForEach(Array(filteredTracks.enumerated()), id: \.element.id) { index, track in
                            let song = track.toPlayableSong()
                            SongRowView(
                                song: song,
                                rank: index + 1,
                                showArtwork: true,
                                isCurrent: player.currentSong?.id == song.id,
                                isPlaying: player.isPlaying
                            ) {
                                player.play(song: song, in: playableQueue, using: ncmService)
                            }
                            .frostedListRowBackground()
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    deleteTrack(track)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button {
                                    editingTrack = track
                                } label: {
                                    Label("编辑", systemImage: "pencil")
                                }
                                .tint(.indigo)
                            }
                            .contextMenu {
                                Button {
                                    player.play(song: song, in: playableQueue, using: ncmService)
                                } label: {
                                    Label("播放", systemImage: "play.fill")
                                }

                                Button {
                                    player.insertNext(song, using: ncmService)
                                } label: {
                                    Label("下一首播放", systemImage: "text.insert")
                                }

                                Button {
                                    editingTrack = track
                                } label: {
                                    Label("编辑歌曲信息", systemImage: "pencil")
                                }

                                Button(role: .destructive) {
                                    deleteTrack(track)
                                } label: {
                                    Label("从本地曲库移除", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                player.playAll(playableQueue, using: ncmService)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "play.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(accent)
                                    Text("播放全部")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.primary)
                                    Text("(\(playableQueue.count))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(playableQueue.isEmpty)

                            Spacer()
                        }
                        .textCase(nil)
                        .padding(.bottom, 2)
                    }
                }
            }
            Section {
                Color.clear
                    .frame(height: pageInsets.bottom)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.trailing, 16, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(Color.clear)
        .contentMargins(.top, pageInsets.top, for: .scrollIndicators)
        .contentMargins(.bottom, pageInsets.bottom, for: .scrollIndicators)
        .ignoresSafeArea(.all, edges: [.top, .bottom])
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: true
        ) { result in
            handleFileImport(result)
        }
        .sheet(item: $editingTrack) { track in
            EditLocalTrackSheet(track: track)
        }
    }

    // MARK: - Subviews

    private var summaryCard: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: themeManager?.currentTheme.previewColors ?? [accent, .orange],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 56, height: 56)

                Image(systemName: "music.note.house.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("本地曲库")
                    .font(.headline)
                Text(tracks.isEmpty ? "导入 MP3、M4A、FLAC、WAV 等音频文件" : "\(tracks.count) 首歌曲 · 共 \(totalDurationText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                showImporter = true
            } label: {
                HStack(spacing: 4) {
                    if isImporting {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "square.and.arrow.down")
                            .font(.caption.weight(.semibold))
                    }
                    Text("导入")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isImporting)
        }
    }

    private var filterAndSortBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.subheadline)
            TextField("筛选本地歌曲、歌手或专辑", text: $filterText)
                .font(.subheadline)
            if !filterText.isEmpty {
                Button {
                    filterText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }

            Menu {
                ForEach(SortOption.allCases) { option in
                    Button {
                        sortOption = option
                    } label: {
                        HStack {
                            Text(option.rawValue)
                            if sortOption == option {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.caption)
                    Text(sortOption.rawValue)
                        .font(.caption.weight(.medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color(.tertiarySystemFill), in: Capsule())
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 14) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 42))
                .foregroundStyle(.secondary)
            Text("还没有导入本地音乐")
                .font(.headline)
            Text("支持从「文件」App 导入音频，自动解析歌名、歌手、专辑与封面信息。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button {
                showImporter = true
            } label: {
                Label("选择音频文件导入", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(accent, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, minHeight: 260)
    }

    // MARK: - Actions

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            importNotice = "导入取消或失败：\(error.localizedDescription)"
        case .success(let urls):
            guard !urls.isEmpty else { return }
            isImporting = true
            Task {
                var importedCount = 0
                var failedCount = 0
                for url in urls {
                    do {
                        let track = try await LocalMusicStorage.importAudioFile(from: url)
                        modelContext.insert(track)
                        importedCount += 1
                    } catch {
                        failedCount += 1
                    }
                }
                try? modelContext.save()
                isImporting = false
                if failedCount == 0 {
                    importNotice = "成功导入 \(importedCount) 首本地歌曲"
                } else {
                    importNotice = "导入完成：成功 \(importedCount) 首，失败 \(failedCount) 首"
                }
            }
        }
    }

    private func deleteTrack(_ track: LocalTrack) {
        let stableId = track.stableSongId
        if player.currentSong?.id == stableId {
            player.stop()
        }
        downloadManager?.handleDeletedLocalTrack(sourceSongId: track.sourceSongId)
        LocalMusicStorage.removeAudioFile(named: track.fileName)
        modelContext.delete(track)
        try? modelContext.save()
    }
}

// MARK: - Edit Local Track Metadata Sheet

private struct EditLocalTrackSheet: View {
    @Bindable var track: LocalTrack

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var title: String
    @State private var artist: String
    @State private var album: String

    init(track: LocalTrack) {
        self.track = track
        _title = State(initialValue: track.title)
        _artist = State(initialValue: track.artist)
        _album = State(initialValue: track.album)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("歌曲元信息") {
                    TextField("歌曲名", text: $title)
                    TextField("歌手", text: $artist)
                    TextField("专辑", text: $album)
                }
                .frostedListRowBackground()
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("编辑本地歌曲")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmedTitle.isEmpty {
                            track.title = trimmedTitle
                        }
                        let trimmedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
                        track.artist = trimmedArtist.isEmpty ? "未知歌手" : trimmedArtist
                        track.album = album.trimmingCharacters(in: .whitespacesAndNewlines)
                        try? modelContext.save()
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationBackground(.ultraThinMaterial)
    }
}

#Preview {
    NavigationStack {
        LocalMusicView()
    }
    .modelContainer(for: [LocalTrack.self, CustomPlaylist.self, SavedPlaylistSong.self, SavedOnlinePlaylist.self, SavedAlbum.self], inMemory: true)
    .environment(NCMService())
    .environment(AudioPlayerManager())
    .environment(AppRouter())
}
