//
//  WidgetAppIntents.swift
//  glMusic-ios
//

import AppIntents
import Foundation
import WidgetKit

struct TogglePlayPauseIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "播放/暂停"
    static var description = IntentDescription("切换当前歌曲的播放或暂停状态")

    func perform() async throws -> some IntentResult {
        var snapshot = WidgetSharedStore.loadSnapshot()
        if snapshot.songId != nil {
            snapshot.isPlaying.toggle()
            snapshot.updatedAt = .now
            WidgetSharedStore.saveSnapshot(snapshot)
        }
        WidgetSharedStore.enqueueCommand(WidgetPendingCommand(action: .togglePlayPause))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct NextTrackIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "下一首"
    static var description = IntentDescription("切换到播放队列中的下一首歌曲")

    func perform() async throws -> some IntentResult {
        WidgetSharedStore.enqueueCommand(WidgetPendingCommand(action: .nextTrack))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct PreviousTrackIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "上一首"
    static var description = IntentDescription("切换到播放队列中的上一首歌曲")

    func perform() async throws -> some IntentResult {
        WidgetSharedStore.enqueueCommand(WidgetPendingCommand(action: .previousTrack))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct ToggleFavoriteIntent: AppIntent {
    static var title: LocalizedStringResource = "喜欢/取消喜欢"
    static var description = IntentDescription("将当前歌曲加入或移出我喜欢的音乐")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        var snapshot = WidgetSharedStore.loadSnapshot()
        if snapshot.songId != nil {
            snapshot.isLiked.toggle()
            snapshot.updatedAt = .now
            WidgetSharedStore.saveSnapshot(snapshot)
        }
        WidgetSharedStore.enqueueCommand(WidgetPendingCommand(action: .toggleFavorite))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct PlayQueueTrackIntent: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "播放队列曲目"
    static var description = IntentDescription("播放待播队列中的指定歌曲")

    @Parameter(title: "队列索引")
    var queueIndex: Int

    init() {
        self.queueIndex = 0
    }

    init(queueIndex: Int) {
        self.queueIndex = queueIndex
    }

    func perform() async throws -> some IntentResult {
        WidgetSharedStore.enqueueCommand(WidgetPendingCommand(action: .playQueueIndex, queueIndex: queueIndex))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
