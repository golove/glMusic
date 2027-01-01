//
//  CustomPlaylistDetailView.swift
//  glMusic
//
//  Created by go love on 11/10/26.
//

import SwiftUI

struct CustomPlaylistDetailView: View {
    let playlistId: String
    var onBack: (() -> Void)?
    var onDelete: (() -> Void)?

    @Environment(ThemeManager.self) private var themeManager
    private var playlistManager = CustomPlaylistManager.shared

    @State private var showRenameSheet = false
    @State private var newName = ""
    @State private var newDesc = ""
    @State private var showDeleteConfirm = false
    @State private var tableWidth: CGFloat = 0

    private var playlist: CustomPlaylist? {
        playlistManager.playlist(withId: playlistId)
    }

    var body: some View {
        let currentPlaylist = playlist
        let hasSongs = !(currentPlaylist?.songs.isEmpty ?? true)

        CollapsingDetailScrollView(
            onBack: onBack,
            coverURL: currentPlaylist?.coverUrl,
            coverPlaceholderIcon: "music.note.list",
            title: currentPlaylist?.name ?? "自建歌单".localized,
            compactSubtitle: currentPlaylist.map { String(format: "%d 首歌曲".localized, $0.trackCount) },
            expandedCoverSize: 180,
            expandedHeaderHeight: 200,
            collapsedHeaderHeight: 60,
            tableHeaderHeight: hasSongs ? 22 : 0
        ) {
            if let currentPlaylist {
                expandedInfoSection(currentPlaylist)
            }
        } compactTrailing: {
            if let currentPlaylist {
                HStack(spacing: 8) {
                    if !currentPlaylist.songs.isEmpty {
                        PlaybackActionBar(
                            songs: currentPlaylist.songs,
                            downloadHelpText: "下载此歌单中的全部歌曲到本地".localized,
                            isCompact: true
                        )
                    }

                    Button {
                        newName = currentPlaylist.name
                        newDesc = currentPlaylist.description
                        showRenameSheet = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 30, height: 30)
                            .background(.quaternary, in: Circle())
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                    .help("编辑歌单名称与描述".localized)
                }
            }
        } tableHeader: {
            if hasSongs {
                SongTableHeader()
                    .tableHeaderFrame(measuredWidth: tableWidth)
            }
        } content: {
            if let currentPlaylist {
                if currentPlaylist.songs.isEmpty {
                    ContentStateView(
                        icon: "music.note",
                        title: "歌单暂无歌曲".localized,
                        subtitle: "在任意歌曲右键选择「添加到歌单」即可收藏至此".localized
                    )
                    .padding(.top, 40)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(currentPlaylist.songs.indexed()) { item in
                            UnifiedSongRow(
                                song: item.element,
                                index: item.index + 1,
                                allSongs: currentPlaylist.songs,
                                onDeleteFromPlaylist: {
                                    playlistManager.removeSong(songId: item.element.id, fromPlaylistId: playlistId)
                                }
                            )
                        }
                    }
                    .measureTableWidth($tableWidth)
                    .padding(.bottom, 120)
                }
            } else {
                ContentStateView(icon: "music.note", title: "歌单不存在或已删除".localized)
                    .padding(.bottom, 120)
            }
        }
        .sheet(isPresented: $showRenameSheet) {
            renameSheet
        }
        .confirmationDialog(
            "确认删除该自建歌单？".localized,
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("删除歌单".localized, role: .destructive) {
                playlistManager.deletePlaylist(id: playlistId)
                onDelete?()
            }
            Button("取消".localized, role: .cancel) {}
        } message: {
            Text("歌单删除后不可恢复，但不会删除已下载的本地歌曲文件。".localized)
        }
    }

    private func expandedInfoSection(_ currentPlaylist: CustomPlaylist) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("自建歌单".localized)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            Text(currentPlaylist.name)
                .font(.title.bold())
                .lineLimit(2)

            if !currentPlaylist.description.isEmpty {
                Text(currentPlaylist.description)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            Text(String(format: "%d 首歌曲".localized, currentPlaylist.trackCount))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Spacer(minLength: 4)

            HStack(spacing: 12) {
                if !currentPlaylist.songs.isEmpty {
                    PlaybackActionBar(songs: currentPlaylist.songs, downloadHelpText: "下载此歌单中的全部歌曲到本地".localized)
                } else {
                    Spacer()
                }

                Button {
                    newName = currentPlaylist.name
                    newDesc = currentPlaylist.description
                    showRenameSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "pencil")
                        Text("编辑".localized)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.quaternary, in: Capsule())
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .help("编辑歌单名称与描述".localized)

                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12))
                        .foregroundStyle(.red.opacity(0.85))
                        .frame(width: 32, height: 32)
                        .background(Color.red.opacity(0.1), in: Circle())
                }
                .buttonStyle(.plain)
                .help("删除歌单".localized)
            }
            .padding(.bottom, 12)
        }
        .padding(.top, 10)
        .frame(height: 200)
    }

    private var renameSheet: some View {
        VStack(spacing: 16) {
            Text("编辑歌单信息".localized)
                .font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                Text("歌单名称".localized)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("歌单名称".localized, text: $newName)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("歌单描述 (可选)".localized)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("简短描述该歌单".localized, text: $newDesc)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Button("取消".localized) {
                    showRenameSheet = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("保存".localized) {
                    playlistManager.renamePlaylist(id: playlistId, newName: newName, newDescription: newDesc)
                    showRenameSheet = false
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(themeManager.accentColor)
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.top, 8)
        }
        .padding(20)
        .frame(width: 340)
    }
}
