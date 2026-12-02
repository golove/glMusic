import SwiftUI


struct HistoryRowView: View {
    let item: PlayHistoryItem
    let index: Int
    let allSongs: [APISong]
    var onRemove: () -> Void

    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    @State private var isHovered = false
    @State private var hoverDebounceTask: Task<Void, Never>?

    private var song: APISong { item.song }

    var body: some View {
        let isCurrent = player.currentSong?.id == song.id
        let isLiked = player.isLiked(song.id)
        let isDownloaded = DownloadManager.shared.downloadedSongIds.contains(song.id)
        let isDownloading = DownloadManager.shared.isDownloading(song.id)
        let showActions = isHovered || isLiked || isDownloaded || isDownloading

        HStack(spacing: 0) {
            // 序号 / 状态指示器
            ZStack {
                if isCurrent {
                    Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(themeManager.accentColor)
                } else if isHovered {
                    Image(systemName: "play.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.primary)
                } else {
                    Text("\(index)")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 36)

            // 封面 + 标题 + 操作按钮
            HStack(spacing: 10) {
                // 封面采用纯底层的 ImageIO 下采样微缩图引擎 (带 120ms 滚动节流)
                SongCoverThumbnailView(songId: song.id, coverUrl: song.coverUrl, size: 36)

                // 标题与操作
                HStack(spacing: 8) {
                    Text(song.name)
                        .font(.system(size: 13, weight: isCurrent ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? themeManager.accentColor : .primary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Button {
                            player.toggleLike(for: song)
                        } label: {
                            Image(systemName: isLiked ? "heart.fill" : "heart")
                                .font(.system(size: 11))
                                .foregroundStyle(isLiked ? themeManager.accentColor : .secondary)
                        }
                        .buttonStyle(.plain)

                        DownloadButton(song: song, iconSize: 11, hasContextMenu: false)
                    }
                    .opacity(showActions ? 1 : 0)
                    .allowsHitTesting(showActions)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // 歌手
            Text(song.displayArtist)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 160, alignment: .leading)

            // 专辑
            Text(song.displayAlbum)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 150, alignment: .leading)

            // 播放时间 + 播放次数提示
            HStack(spacing: 6) {
                Text(item.relativeTimeText)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                if item.playCount > 1 {
                    Text("\(item.playCount)x")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(themeManager.accentColor)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(themeManager.accentColor.opacity(0.12), in: Capsule())
                        .help(String(format: "已听过 %d 次".localized, item.playCount))
                }
            }
            .frame(width: 120, alignment: .leading)

            // 时长与单行删除 (常驻占位，仅透明度切换避免重排)
            HStack(spacing: 8) {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
                .help("从历史中移除".localized)
                .opacity(isHovered ? 1 : 0)
                .allowsHitTesting(isHovered)

                Text(song.durationText)
                    .font(.system(size: 13).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .trailing)
            }
            .frame(width: 60, alignment: .trailing)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 6)
        .frame(height: 48) // 锁定固定 48px 行高
        .background(
            isHovered
                ? Color.primary.opacity(0.04)
                : (isCurrent ? themeManager.accentColor.opacity(0.06) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            hoverDebounceTask?.cancel()
            if hovering {
                hoverDebounceTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 80_000_000) // 80ms 防抖
                    guard !Task.isCancelled else { return }
                    isHovered = true
                }
            } else {
                isHovered = false
            }
        }
        .onTapGesture {
            if let idx = allSongs.firstIndex(where: { $0.id == song.id }) {
                player.playAll(allSongs, from: idx)
            } else {
                player.play(song)
            }
        }
        .contextMenu {
            Button {
                player.play(song)
            } label: {
                Label("立即播放".localized, systemImage: "play.fill")
            }

            Button {
                player.playNext(song)
            } label: {
                Label("下一首播放".localized, systemImage: "text.insert")
            }

            Button {
                player.addToPlaylist(song)
            } label: {
                Label("添加到播放列表".localized, systemImage: "text.badge.plus")
            }

            // MARK: - 添加到自建歌单
            AddToPlaylistMenu(song: song)

            Divider()

            Button {
                player.toggleLike(for: song)
            } label: {
                Label((player.isLiked(song.id) ? "取消喜欢" : "喜欢这首歌").localized,
                      systemImage: player.isLiked(song.id) ? "heart.slash" : "heart")
            }

            if DownloadManager.shared.downloadedSongIds.contains(song.id) {
                Button {
                    DownloadManager.shared.revealInFinder(song.id)
                } label: {
                    Label("在访达中显示".localized, systemImage: "folder")
                }
            } else {
                Button {
                    DownloadManager.shared.downloadSong(song)
                } label: {
                    Label("下载歌曲".localized, systemImage: "arrow.down.circle")
                }
            }

            Divider()

            Button(role: .destructive, action: onRemove) {
                Label("从历史中移除".localized, systemImage: "trash")
            }
        }
    }
}

#Preview {
    HistoryView()
        .frame(width: 1200)
        .environment(PlayerManager())
        .environment(ThemeManager.shared)
        .environment(LanguageManager.shared)
}
