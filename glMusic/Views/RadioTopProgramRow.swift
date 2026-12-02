import SwiftUI

// MARK: - Radio Top Program Row (热门广播节目行)

struct RadioTopProgramRow: View {
    let program: APIDJProgram
    let rank: Int
    let isPlaying: Bool
    var onPlay: (() -> Void)?

    @State private var isHovered = false
    @Environment(PlayerManager.self) private var player

    var body: some View {
        HStack(spacing: 12) {
            // 排名
            Text("\(rank)")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(rank <= 3 ? .pink : .secondary)
                .frame(width: 20, alignment: .center)

            // 封面与播放悬停
            ZStack {
                CachedAsyncCoverView(
                    urlString: program.displayCover ?? program.coverUrl?.httpsURL,
                    placeholderIcon: "music.note",
                    targetSize: 48,
                    cornerRadius: 6,
                    cancelOnDisappear: true,
                    fixedSize: true
                )

                if isHovered || isPlaying {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.black.opacity(0.45))
                        .frame(width: 48, height: 48)

                    Image(systemName: isPlaying ? "speaker.wave.3.fill" : "play.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                }
            }

            // 节目名称与所属电台
            VStack(alignment: .leading, spacing: 3) {
                Text(program.name)
                    .font(.system(size: 13, weight: isPlaying ? .semibold : .medium))
                    .foregroundStyle(isPlaying ? .pink : .primary)
                    .lineLimit(1)

                Text(program.radio?.name ?? program.djHost?.nickname ?? "广播电台".localized)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // 收听量与时长
            HStack(spacing: 8) {
                Text(program.displayListenerCount)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                Text(program.durationText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }

            // 下载按钮
            if let song = program.asAPISong {
                let showDownload = isHovered
                    || DownloadManager.shared.isDownloaded(song.id)
                    || DownloadManager.shared.isDownloading(song.id)
                DownloadButton(song: song)
                    .opacity(showDownload ? 1.0 : 0.0)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isHovered ? Color.primary.opacity(0.04) : (isPlaying ? Color.pink.opacity(0.06) : Color.clear))
        )
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onHover { isHovering in isHovered = isHovering }
        .onTapGesture {
            onPlay?()
        }
        .contextMenu {
            if let song = program.asAPISong {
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
                    Label("添加到待播列表".localized, systemImage: "text.badge.plus")
                }

                Divider()

                if DownloadManager.shared.isDownloaded(song.id) {
                    Button {
                        DownloadManager.shared.revealInFinder(song.id)
                    } label: {
                        Label("在访达中显示".localized, systemImage: "folder")
                    }

                    Button(role: .destructive) {
                        DownloadManager.shared.deleteDownload(song.id)
                    } label: {
                        Label("删除已下载文件".localized, systemImage: "trash")
                    }
                } else {
                    Button {
                        DownloadManager.shared.downloadSong(song)
                    } label: {
                        Label("下载节目".localized, systemImage: "arrow.down.circle")
                    }
                }

                Divider()

                Button {
                    player.toggleLike(for: song)
                } label: {
                    Label((player.isLiked(song.id) ? "取消喜欢" : "喜欢此节目").localized,
                          systemImage: player.isLiked(song.id) ? "heart.slash" : "heart")
                }
            }
        }
    }
}
