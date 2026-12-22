//
//  glMusicWidget.swift
//  glMusicWidget
//

import AppIntents
import SwiftUI
import WidgetKit

struct MusicWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetPlaybackSnapshot
    let coverImage: UIImage?
    let upNextCovers: [Int: UIImage]
}

struct MusicWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> MusicWidgetEntry {
        MusicWidgetEntry(
            date: .now,
            snapshot: WidgetPlaybackSnapshot(
                songId: 1,
                title: "Midnight City",
                artist: "M83",
                album: "Hurry Up, We're Dreaming",
                sourceLabel: "每日推荐",
                isPlaying: true,
                isLiked: true,
                progress: 0.62,
                currentTimeText: "02:31",
                durationText: "04:03",
                coverFileName: nil,
                upNext: [
                    WidgetQueueItem(id: 2, queueIndex: 1, name: "Wait", artistsText: "M83", durationText: "05:43", coverFileName: nil),
                    WidgetQueueItem(id: 3, queueIndex: 2, name: "Nightcall", artistsText: "Kavinsky", durationText: "04:18", coverFileName: nil),
                    WidgetQueueItem(id: 4, queueIndex: 3, name: "Instant Crush", artistsText: "Daft Punk", durationText: "05:37", coverFileName: nil)
                ],
                previous: WidgetQueueItem(id: 5, queueIndex: 0, name: "Outro", artistsText: "M83", durationText: "04:07", coverFileName: nil),
                updatedAt: .now
            ),
            coverImage: nil,
            upNextCovers: [:]
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (MusicWidgetEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        completion(loadCurrentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MusicWidgetEntry>) -> Void) {
        let snapshot = WidgetSharedStore.loadSnapshot()
        var entries = [makeEntry(date: .now, snapshot: snapshot)]

        // Precompute entries for up-next songs at their estimated start
        // times (2026-12-21). A natural song change then needs no timeline
        // reload, which is what exhausted the daily refresh budget and
        // froze the widget on the placeholder. Manual actions (pause,
        // skip, seek) still reload from the app and rebuild this schedule.
        if snapshot.isPlaying, let interval = snapshot.playbackInterval {
            var start = interval.upperBound
            var previous: WidgetQueueItem? = WidgetQueueItem(
                id: snapshot.songId ?? -1,
                queueIndex: -1,
                name: snapshot.title,
                artistsText: snapshot.artist,
                durationText: snapshot.durationText,
                coverFileName: snapshot.coverFileName,
                durationSeconds: snapshot.durationSeconds,
                albumName: snapshot.album
            )
            for (index, item) in snapshot.upNext.enumerated() {
                guard let duration = item.durationSeconds, duration > 0 else { break }
                let future = WidgetPlaybackSnapshot(
                    songId: item.id,
                    title: item.name,
                    artist: item.artistsText,
                    album: item.albumName ?? "",
                    sourceLabel: snapshot.sourceLabel,
                    isPlaying: true,
                    isLiked: false,
                    progress: 0,
                    currentTimeText: "00:00",
                    durationText: item.durationText,
                    coverFileName: item.coverFileName,
                    upNext: Array(snapshot.upNext.dropFirst(index + 1)),
                    previous: previous,
                    updatedAt: start,
                    elapsedSeconds: 0,
                    durationSeconds: duration
                )
                entries.append(makeEntry(date: start, snapshot: future))
                previous = item
                start = start.addingTimeInterval(duration)
            }
            completion(Timeline(entries: entries, policy: .after(start)))
            return
        }

        let refreshDate = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1800)
        completion(Timeline(entries: entries, policy: .after(refreshDate)))
    }

    private func makeEntry(date: Date, snapshot: WidgetPlaybackSnapshot) -> MusicWidgetEntry {
        let cover = WidgetSharedStore.loadCoverImage(fileName: snapshot.coverFileName)
        var upNextCovers: [Int: UIImage] = [:]
        for item in ([snapshot.previous] + snapshot.upNext).compactMap({ $0 }) {
            if let img = WidgetSharedStore.loadCoverImage(fileName: item.coverFileName) {
                upNextCovers[item.id] = img
            }
        }
        return MusicWidgetEntry(
            date: date,
            snapshot: snapshot,
            coverImage: cover,
            upNextCovers: upNextCovers
        )
    }

    private func loadCurrentEntry() -> MusicWidgetEntry {
        let snapshot = WidgetSharedStore.loadSnapshot()
        let cover = WidgetSharedStore.loadCoverImage(fileName: snapshot.coverFileName)
        var upNextCovers: [Int: UIImage] = [:]
        for item in ([snapshot.previous] + snapshot.upNext).compactMap({ $0 }) {
            if let img = WidgetSharedStore.loadCoverImage(fileName: item.coverFileName) {
                upNextCovers[item.id] = img
            }
        }
        return MusicWidgetEntry(
            date: .now,
            snapshot: snapshot,
            coverImage: cover,
            upNextCovers: upNextCovers
        )
    }
}

struct glMusicWidget: Widget {
    // Kind bumped 2026-12-20 (V2) and again 2026-12-21 (V3): each old kind's
    // refresh budget was exhausted and the system kept serving its archived
    // placeholder view. V3 ships with precomputed timeline entries and
    // coalesced reloads so the budget should no longer drain.
    let kind: String = "glMusicWidgetV3"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MusicWidgetProvider()) { entry in
            glMusicWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetAtmosphericBackground(coverImage: entry.coverImage)
                }
        }
        .configurationDisplayName("glMusic 播放控制")
        .description("实时显示当前播放歌曲、专辑氛围背景与快捷播控")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Atmospheric Background (Matches MiniPlayerBar / Lyrics View)

struct WidgetAtmosphericBackground: View {
    let coverImage: UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(red: 0.09, green: 0.09, blue: 0.13)

                if let coverImage {
                    Image(uiImage: coverImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width * 1.4, height: geo.size.height * 1.4)
                        .blur(radius: 42)
                        .saturation(1.35)
                        .opacity(0.76)

                    Image(uiImage: coverImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width * 1.0, height: geo.size.height * 0.8)
                        .offset(x: -geo.size.width * 0.12, y: -geo.size.height * 0.14)
                        .blur(radius: 30)
                        .saturation(1.45)
                        .opacity(0.38)
                } else {
                    RadialGradient(
                        colors: [Color(red: 0.22, green: 0.26, blue: 0.45).opacity(0.65), .clear],
                        center: .topLeading,
                        startRadius: 10,
                        endRadius: max(geo.size.width, geo.size.height) * 0.9
                    )
                    RadialGradient(
                        colors: [Color(red: 0.10, green: 0.42, blue: 0.45).opacity(0.55), .clear],
                        center: .bottomTrailing,
                        startRadius: 10,
                        endRadius: max(geo.size.width, geo.size.height) * 0.85
                    )
                }

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.14),
                        Color.black.opacity(0.20),
                        Color.black.opacity(0.32)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }
}

// MARK: - Entry View

struct glMusicWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MusicWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            SmallMusicWidgetView(entry: entry)
        case .systemMedium:
            MediumMusicWidgetView(entry: entry)
        case .systemLarge:
            LargeMusicWidgetView(entry: entry)
        default:
            MediumMusicWidgetView(entry: entry)
        }
    }
}

// MARK: - Shared Subviews

private struct WidgetArtworkView: View {
    let image: UIImage?
    let size: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.25, green: 0.29, blue: 0.48),
                        Color(red: 0.14, green: 0.16, blue: 0.25)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay {
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.38, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4)
    }
}

private struct WidgetLogoMark: View {
    let size: CGFloat

    var body: some View {
        Image("WidgetLogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

private struct WidgetProgressBar: View {
    let snapshot: WidgetPlaybackSnapshot

    var body: some View {
        Group {
        if let interval = snapshot.playbackInterval {
            // System-driven live progress; animates without timeline reloads.
            ProgressView(
                timerInterval: interval,
                countsDown: false,
                label: { EmptyView() },
                currentValueLabel: { EmptyView() }
            )
            .progressViewStyle(.linear)
            .tint(.white)
            .id(snapshot.songId ?? -1)
        } else {
            staticBar(progress: snapshot.progress)
        }
        }
        // No animation: on track change the system would otherwise animate
        // the progress from the old interval to the new one (visible jump).
        .transaction { $0.animation = nil }
        .contentTransition(.identity)
    }

    private func staticBar(progress: Double) -> some View {
        GeometryReader { geo in
            let clamped = min(max(progress, 0), 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                Capsule()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: max(0, geo.size.width * clamped))
            }
        }
        .frame(height: 2.5)
    }
}

extension MusicWidgetEntry {
    /// Cover strip window: previous, current, then up next — shifts as the song changes.
    var stripItems: [(item: WidgetQueueItem, isCurrent: Bool)] {
        let current = WidgetQueueItem(
            id: snapshot.songId ?? -1,
            queueIndex: -1,
            name: snapshot.title,
            artistsText: snapshot.artist,
            durationText: snapshot.durationText,
            coverFileName: snapshot.coverFileName
        )
        var items: [(WidgetQueueItem, Bool)] = []
        if let previous = snapshot.previous {
            items.append((previous, false))
        }
        items.append((current, true))
        items.append(contentsOf: snapshot.upNext.map { ($0, false) })
        return Array(items.prefix(4)).map { (item: $0.0, isCurrent: $0.1) }
    }
}

// MARK: - Small Widget (2x2)

private struct SmallMusicWidgetView: View {
    let entry: MusicWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                WidgetArtworkView(image: entry.coverImage, size: 54, cornerRadius: 12)
                Spacer()
                WidgetLogoMark(size: 20)
            }

            Spacer(minLength: 6)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.snapshot.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(entry.snapshot.artist)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            WidgetProgressBar(snapshot: entry.snapshot)

            Spacer(minLength: 8)

            HStack {
                Button(intent: TogglePlayPauseIntent()) {
                    Image(systemName: entry.snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 24)
                }
                .buttonStyle(.plain)

                Spacer()

                Button(intent: NextTrackIntent()) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 28, height: 24)
                }
                .buttonStyle(.plain)

                Spacer()

                Button(intent: ToggleFavoriteIntent()) {
                    Image(systemName: entry.snapshot.isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(entry.snapshot.isLiked ? Color(red: 1.0, green: 0.275, blue: 0.373) : .white.opacity(0.88))
                        .frame(width: 28, height: 24)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
    }
}

// MARK: - Medium Widget (4x2) — compact Spotify-style

private struct MediumMusicWidgetView: View {
    let entry: MusicWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                WidgetArtworkView(image: entry.coverImage, size: 46, cornerRadius: 8)

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.snapshot.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(entry.snapshot.artist)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }

                Spacer(minLength: 2)

                Button(intent: PreviousTrackIntent()) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 26, height: 38)
                }
                .buttonStyle(.plain)

                Button(intent: TogglePlayPauseIntent()) {
                    Image(systemName: entry.snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                }
                .buttonStyle(.plain)

                Button(intent: NextTrackIntent()) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 26, height: 38)
                }
                .buttonStyle(.plain)
            }

            WidgetProgressBar(snapshot: entry.snapshot)

            HStack(alignment: .top, spacing: 6) {
                ForEach(entry.stripItems, id: \.item.queueIndex) { strip in
                    stripCell(strip.item, isCurrent: strip.isCurrent)
                }
                if entry.stripItems.count < 4 {
                    ForEach(0..<(4 - entry.stripItems.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(2)
        .overlay(alignment: .topTrailing) {
            WidgetLogoMark(size: 20)
                .offset(x: 6, y: -6)
        }
    }

    @ViewBuilder
    private func stripCell(_ item: WidgetQueueItem, isCurrent: Bool) -> some View {
        let cell = VStack(spacing: 3) {
            WidgetArtworkView(
                image: isCurrent ? entry.coverImage : entry.upNextCovers[item.id],
                size: 62,
                cornerRadius: 10
            )
            .overlay {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white, lineWidth: 2)
                }
            }
            .opacity(isCurrent ? 1 : 0.82)
        }
        .frame(maxWidth: .infinity)

        if isCurrent {
            Button(intent: TogglePlayPauseIntent()) { cell }
                .buttonStyle(.plain)
        } else {
            Button(intent: PlayQueueTrackIntent(queueIndex: item.queueIndex)) { cell }
                .buttonStyle(.plain)
        }
    }
}

// MARK: - Large Widget (4x4)

private struct LargeMusicWidgetView: View {
    let entry: MusicWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header: cover + title/artist + logo
            HStack(alignment: .center, spacing: 12) {
                WidgetArtworkView(image: entry.coverImage, size: 68, cornerRadius: 12)

                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.snapshot.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(entry.snapshot.artist)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button(intent: PreviousTrackIntent()) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 26, height: 44)
                }
                .buttonStyle(.plain)

                Button(intent: TogglePlayPauseIntent()) {
                    Image(systemName: entry.snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 44)
                }
                .buttonStyle(.plain)

                Button(intent: NextTrackIntent()) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 26, height: 44)
                }
                .buttonStyle(.plain)
            }

            // Progress
            VStack(spacing: 4) {
                WidgetProgressBar(snapshot: entry.snapshot)
                HStack {
                    Group {
                        if let interval = entry.snapshot.playbackInterval {
                            Text(timerInterval: interval, countsDown: false)
                        } else {
                            Text(entry.snapshot.currentTimeText)
                        }
                    }
                    Spacer()
                    Text(entry.snapshot.durationText)
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.white.opacity(0.65))
            }

            // Up next list
            if !entry.snapshot.upNext.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("接下来播放")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.65))

                    ForEach(Array(entry.snapshot.upNext.prefix(4)), id: \.queueIndex) { item in
                        Button(intent: PlayQueueTrackIntent(queueIndex: item.queueIndex)) {
                            HStack(spacing: 10) {
                                WidgetArtworkView(image: entry.upNextCovers[item.id], size: 42, cornerRadius: 8)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(item.artistsText)
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.65))
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 4)

                                Text(item.durationText)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.55))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .topTrailing) {
            WidgetLogoMark(size: 20)
                .offset(x: 6, y: -6)
        }
    }
}
