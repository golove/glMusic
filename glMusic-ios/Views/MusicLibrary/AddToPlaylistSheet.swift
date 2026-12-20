//
//  AddToPlaylistSheet.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftData
import SwiftUI

struct AddToPlaylistSheet: View {
    let song: NCMSong

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }
    @Query(sort: \CustomPlaylist.updatedAt, order: .reverse) private var playlists: [CustomPlaylist]

    @State private var showCreateAlert = false
    @State private var newPlaylistName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        ArtworkImage(
                            url: song.coverURL,
                            localData: song.localArtworkData,
                            localCacheKey: song.localTrackUUID?.uuidString,
                            cornerRadius: 8
                        )
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.name)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(song.artistsText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .frostedListRowBackground()

                Section("选择目标歌单") {
                    Button {
                        newPlaylistName = ""
                        showCreateAlert = true
                    } label: {
                        Label("新建自建歌单", systemImage: "plus.circle.fill")
                            .foregroundStyle(accent)
                    }

                    ForEach(playlists) { playlist in
                        let alreadyAdded = playlist.songs.contains {
                            if let uuid = song.localTrackUUID, let savedUuid = $0.localTrackUUID {
                                return uuid == savedUuid
                            }
                            return $0.songId == song.id
                        }
                        Button {
                            if !alreadyAdded {
                                addSong(to: playlist)
                            }
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                ArtworkImage(
                                    url: playlist.coverURL,
                                    cornerRadius: 8,
                                    placeholderIcon: playlist.isFavorites ? "heart.fill" : "music.note.list"
                                )
                                .frame(width: 44, height: 44)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(playlist.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text("\(playlist.songs.count) 首歌曲")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if alreadyAdded {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                            }
                        }
                    }
                }
                .frostedListRowBackground()
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("添加到歌单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .alert("新建歌单", isPresented: $showCreateAlert) {
                TextField("输入歌单名称", text: $newPlaylistName)
                Button("取消", role: .cancel) {}
                Button("创建并添加") {
                    let trimmed = newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    let playlist = CustomPlaylist(name: trimmed)
                    modelContext.insert(playlist)
                    addSong(to: playlist)
                    dismiss()
                }
            }
            .task {
                LibraryDefaults.ensureFavoritesPlaylist(in: modelContext)
            }
        }
        .presentationBackground(.ultraThinMaterial)
    }

    private func addSong(to playlist: CustomPlaylist) {
        let nextIndex = (playlist.songs.map(\.orderIndex).max() ?? -1) + 1
        let item = SavedPlaylistSong(song: song, orderIndex: nextIndex, playlist: playlist)
        modelContext.insert(item)
        playlist.updatedAt = .now
        try? modelContext.save()
    }
}
