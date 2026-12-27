//
//  glMusic_iosTests.swift
//  glMusic-iosTests
//
//  Created by go love on 12/8/26.
//

import Foundation
import NeteaseCloudMusicAPI
import SwiftData
import SwiftUI
import Testing
@testable import glMusic_ios

@MainActor
private final class MockPlayURLProvider: SongPlayURLProviding {
    var infosById: [Int: SongPlayInfo] = [:]

    func fetchSongPlayInfo(
        id: Int,
        level: SoundQualityType?,
        songTitle: String?,
        artistName: String?,
        durationSeconds: Int
    ) async throws -> SongPlayInfo? {
        infosById[id]
    }
}

@MainActor
struct glMusic_iosTests {

    @Test func httpsURLUpgradesInsecureHTTP() {
        let url = NCMFormatters.httpsURL(from: "http://p1.music.126.net/abc.jpg")
        #expect(url?.absoluteString == "https://p1.music.126.net/abc.jpg")
    }

    @Test func thumbnailURLAppendsParam() {
        let url = NCMFormatters.thumbnailURL(from: "http://p2.music.126.net/cover.jpg", width: 300)
        #expect(url?.absoluteString == "https://p2.music.126.net/cover.jpg?param=300y300")
    }

    @Test func formatCountFormatsWanAndYi() {
        #expect(NCMFormatters.formatCount(850) == "850")
        #expect(NCMFormatters.formatCount(125_000) == "12万")
        #expect(NCMFormatters.formatCount(250_000_000) == "2.5亿")
    }

    @Test func parsesPersonalizedNewsongPayload() {
        let dict: [String: Any] = [
            "id": 1001,
            "name": "测试歌曲",
            "picUrl": "http://p1.music.126.net/art.jpg",
            "song": [
                "id": 2002,
                "name": "测试歌曲",
                "duration": 215_000,
                "artists": [
                    ["id": 88, "name": "歌手A"],
                    ["id": 89, "name": "歌手B"],
                ],
                "album": [
                    "id": 3003,
                    "name": "测试专辑",
                ],
            ] as [String: Any],
        ]

        let song = NCMSong(dict: dict)
        #expect(song?.id == 2002)
        #expect(song?.name == "测试歌曲")
        #expect(song?.artistsText == "歌手A / 歌手B")
        #expect(song?.primaryArtistId == 88)
        #expect(song?.albumId == 3003)
        #expect(song?.albumName == "测试专辑")
        #expect(song?.durationFormatted == "03:35")
        #expect(song?.coverURL?.scheme == "https")
    }

    @Test func parsesToplistWithTracksPreview() {
        let dict: [String: Any] = [
            "id": 19723756,
            "name": "飙升榜",
            "coverImgUrl": "http://p1.music.126.net/toplist.jpg",
            "updateFrequency": "刚刚更新",
            "playCount": 98_000_000,
            "tracks": [
                ["first": "歌1", "second": "歌手1"],
                ["first": "歌2", "second": "歌手2"],
            ],
        ]

        let playlist = NCMPlaylist(dict: dict)
        #expect(playlist?.id == 19723756)
        #expect(playlist?.name == "飙升榜")
        #expect(playlist?.updateFrequency == "刚刚更新")
        #expect(playlist?.tracksPreview.count == 2)
        #expect(playlist?.tracksPreview.first?.first == "歌1")
    }

    @Test func parsesHotSearchAndSuggestion() {
        let hotDict: [String: Any] = [
            "searchWord": "周杰伦",
            "score": 985_432,
            "content": "经典华语现场合集",
            "iconType": 1,
        ]
        let hot = NCMHotSearchItem(dict: hotDict, rank: 1)
        #expect(hot?.rank == 1)
        #expect(hot?.searchWord == "周杰伦")
        #expect(hot?.isHot == true)

        let sugDict: [String: Any] = [
            "keyword": "晴天",
            "type": 1,
        ]
        let suggestion = NCMSearchSuggestion(dict: sugDict)
        #expect(suggestion?.keyword == "晴天")
        #expect(suggestion?.category == "单曲")
    }

    @Test func parsesArtistAndAlbumArtistId() {
        let artistDict: [String: Any] = [
            "id": 6452,
            "name": "周杰伦",
            "alias": ["Jay Chou"],
            "picUrl": "http://p1.music.126.net/jay.jpg",
            "albumSize": 20,
            "musicSize": 250,
        ]
        let artist = NCMArtist(dict: artistDict)
        #expect(artist?.id == 6452)
        #expect(artist?.name == "周杰伦")
        #expect(artist?.aliasText == "Jay Chou")
        #expect(artist?.avatarURL?.scheme == "https")

        let albumDict: [String: Any] = [
            "id": 18900,
            "name": "叶惠美",
            "artist": ["id": 6452, "name": "周杰伦"],
            "picUrl": "http://p1.music.126.net/album.jpg",
        ]
        let album = NCMAlbum(dict: albumDict)
        #expect(album?.artistId == 6452)
        #expect(album?.artistName == "周杰伦")
    }

    @Test func customPlaylistRoundTripConvertsSavedSong() {
        let song = NCMSong(
            id: 347230,
            name: "海阔天空",
            artistsText: "Beyond",
            albumName: "乐与怒",
            albumId: 34209,
            coverUrlString: "http://p1.music.126.net/beyond.jpg",
            durationMs: 326_000
        )
        let saved = SavedPlaylistSong(song: song, orderIndex: 0)
        let converted = saved.toNCMSong()
        #expect(converted.id == 347230)
        #expect(converted.name == "海阔天空")
        #expect(converted.artistsText == "Beyond")
        #expect(converted.durationFormatted == "05:26")
    }

    @Test func localTrackHasDeterministicNegativeIdAndPlaylistRoundTrip() {
        let uuid = UUID(uuidString: "12345678-1234-1234-1234-1234567890AB")!
        let track = LocalTrack(
            id: uuid,
            title: "本地demo",
            artist: "独立音乐人",
            album: "试听集",
            durationSeconds: 185,
            fileName: "demo.mp3"
        )
        let song1 = track.toPlayableSong()
        let song2 = track.toPlayableSong()

        #expect(song1.id < 0)
        #expect(song1.id == song2.id)
        #expect(song1.isLocal == true)
        #expect(song1.localTrackUUID == uuid)

        let saved = SavedPlaylistSong(song: song1, orderIndex: 0)
        let restored = saved.toNCMSong()
        #expect(restored.localTrackUUID == uuid)
        #expect(restored.localFileURL?.lastPathComponent == "demo.mp3")
        #expect(restored.isLocal == true)
    }

    @Test func parsesSyncedAndTranslatedLyricsAndFindsActiveLine() {
        let lrc = """
        [ti:Sample]
        [00:05.00]First line
        [00:12.50][00:40.00]Chorus line
        [00:25.20]Middle line
        """
        let tlyric = """
        [00:05.10]第一行
        [00:12.50]副歌
        [00:40.00]副歌
        """

        let payload = NCMLyricParser.parse(lrc: lrc, tlyric: tlyric)
        #expect(payload.isTimeSynced == true)
        #expect(payload.lines.count == 4)
        #expect(payload.lines[0].text == "First line")
        #expect(payload.lines[0].translation == "第一行")
        #expect(payload.lines[1].text == "Chorus line")
        #expect(payload.lines[2].text == "Middle line")
        #expect(payload.lines[3].text == "Chorus line")
        #expect(payload.lines[3].translation == "副歌")

        #expect(NCMLyricParser.activeLineIndex(at: 1.0, in: payload.lines) == nil)
        #expect(NCMLyricParser.activeLineIndex(at: 5.0, in: payload.lines) == 0)
        #expect(NCMLyricParser.activeLineIndex(at: 15.0, in: payload.lines) == 1)
        #expect(NCMLyricParser.activeLineIndex(at: 42.0, in: payload.lines) == 3)
    }

    @Test func parsesUntimedLyricsAsFallback() {
        let raw = "纯文本第一行\n\n纯文本第二行"
        let payload = NCMLyricParser.parse(lrc: raw)
        #expect(payload.isTimeSynced == false)
        #expect(payload.lines.count == 2)
        #expect(payload.lines[0].time == nil)
        #expect(payload.lines[1].text == "纯文本第二行")
    }

    @Test func audioPlayerQueueNavigationAndEdits() {
        let mock = MockPlayURLProvider()
        let player = AudioPlayerManager(enableSystemMediaIntegration: false)
        player.playbackMode = .repeatAll

        let s1 = NCMSong(id: 1, name: "Song 1", artistsText: "A", albumName: "")
        let s2 = NCMSong(id: 2, name: "Song 2", artistsText: "B", albumName: "")
        let s3 = NCMSong(id: 3, name: "Song 3", artistsText: "C", albumName: "")
        let s4 = NCMSong(id: 4, name: "Song 4", artistsText: "D", albumName: "")

        player.playAll([s1, s2, s3], startingAt: 0, using: mock)
        #expect(player.currentSong?.id == 1)
        #expect(player.currentIndex == 0)
        #expect(player.canGoNext == true)

        player.insertNext(s4, using: mock)
        #expect(player.queue.map(\.id) == [1, 4, 2, 3])
        #expect(player.currentIndex == 0)

        player.playNext(using: mock)
        #expect(player.currentSong?.id == 4)
        #expect(player.currentIndex == 1)

        player.moveInQueue(from: IndexSet(integer: 0), to: 3)
        #expect(player.queue.map(\.id) == [4, 2, 1, 3])
        #expect(player.currentIndex == 0)

        player.removeFromQueue(at: 1)
        #expect(player.queue.map(\.id) == [4, 1, 3])
        #expect(player.currentIndex == 0)

        player.clearQueueExceptCurrent()
        #expect(player.queue.map(\.id) == [4])
        #expect(player.currentIndex == 0)

        player.stop()
        #expect(player.queue.isEmpty)
        #expect(player.currentSong == nil)
    }

    @Test func extractsOfficialTrialAndUnblockedPlayInfo() {
        let regularResp = APIResponse(
            status: 200,
            body: [
                "code": 200,
                "data": [[
                    "id": 101,
                    "url": "http://m701.music.126.net/regular.mp3",
                    "freeTrialInfo": NSNull(),
                ]] as [[String: Any]],
            ],
            cookies: []
        )
        let regularInfo = NCMService.extractPlayInfo(from: regularResp)
        #expect(regularInfo?.url.absoluteString == "https://m701.music.126.net/regular.mp3")
        #expect(regularInfo?.isUnblocked == false)
        #expect(regularInfo?.isFreeTrial == false)

        let trialResp = APIResponse(
            status: 200,
            body: [
                "code": 200,
                "data": [[
                    "id": 102,
                    "url": "http://m701.music.126.net/trial.mp3",
                    "freeTrialInfo": ["start": 0, "end": 30],
                ]] as [[String: Any]],
            ],
            cookies: []
        )
        let trialInfo = NCMService.extractPlayInfo(from: trialResp)
        #expect(trialInfo?.isFreeTrial == true)
        #expect(trialInfo?.freeTrialSeconds == 30)
        #expect(trialInfo?.isUnblocked == false)

        let unblockResp = APIResponse(
            status: 200,
            body: [
                "code": 200,
                "data": [[
                    "id": 103,
                    "url": "http://cdn.example.com/full.flac",
                    "freeTrialInfo": NSNull(),
                    "_unblocked": true,
                    "_unblockedFrom": "GD音乐台",
                ]] as [[String: Any]],
            ],
            cookies: []
        )
        let unblockInfo = NCMService.extractPlayInfo(from: unblockResp)
        #expect(unblockInfo?.url.absoluteString == "http://cdn.example.com/full.flac")
        #expect(unblockInfo?.isUnblocked == true)
        #expect(unblockInfo?.sourcePlatform == "GD音乐台")
        #expect(unblockInfo?.isFreeTrial == false)
    }

    @Test func parsesAccountProfileWithVIPStatus() {
        let body: [String: Any] = [
            "code": 200,
            "account": ["id": 12345, "vipType": 11],
            "profile": [
                "userId": 12345,
                "nickname": "音乐玩家",
                "avatarUrl": "http://p1.music.126.net/avatar.jpg",
                "vipType": 11,
            ] as [String: Any],
        ]
        let profile = NCMService.parseAccountProfile(from: body)
        #expect(profile?.userId == 12345)
        #expect(profile?.nickname == "音乐玩家")
        #expect(profile?.isVIP == true)
        #expect(profile?.avatarURL?.scheme == "https")

        let accountOnlyBody: [String: Any] = [
            "code": 200,
            "account": ["id": 67890, "vipType": 0],
        ]
        let fallbackProfile = NCMService.parseAccountProfile(from: accountOnlyBody)
        #expect(fallbackProfile?.userId == 67890)
        #expect(fallbackProfile?.nickname == "用户 67890")
        #expect(fallbackProfile?.isVIP == false)
    }

    @Test func ncmServiceRegistersBackendSourcesWhenServerUrlConfigured() {
        let suiteDefaultsKey = "ncm_backend_server_url"
        let previous = UserDefaults.standard.string(forKey: suiteDefaultsKey)
        defer {
            if let previous {
                UserDefaults.standard.set(previous, forKey: suiteDefaultsKey)
            } else {
                UserDefaults.standard.removeObject(forKey: suiteDefaultsKey)
            }
        }

        let service = NCMService(client: NCMClient())
        service.serverUrl = "http://127.0.0.1:3000"
        #expect(service.client.serverUrl == "http://127.0.0.1:3000")
        #expect(service.activeUnblockSourceNames.contains("后端解灰(match)"))
        #expect(service.activeUnblockSourceNames.contains("后端解灰(GD)"))

        service.serverUrl = ""
        #expect(service.client.serverUrl == nil)
    }

    @Test func smartUnblockMatchingHelper() {
        #expect(UnblockMatchingHelper.cleanText("晴天 (Live) - 周杰伦") == "晴天周杰伦")
        #expect(UnblockMatchingHelper.hasNegativeKeyword("晴天 (KTV伴奏)"))
        #expect(!UnblockMatchingHelper.hasNegativeKeyword("晴天"))

        #expect(UnblockMatchingHelper.isMatch(
            candidateTitle: "晴天",
            candidateArtist: "周杰伦",
            candidateDurationSec: 269,
            targetTitle: "晴天",
            targetArtist: "周杰伦",
            targetDurationSec: 269
        ))

        // 多歌手格式匹配
        #expect(UnblockMatchingHelper.isMatch(
            candidateTitle: "珊瑚海",
            candidateArtist: "周杰伦&梁心颐",
            candidateDurationSec: 256,
            targetTitle: "珊瑚海",
            targetArtist: "周杰伦 / 梁心颐",
            targetDurationSec: 255
        ))

        // 拒绝翻唱 / 伴奏 / 时长偏差过大的试听片段
        #expect(!UnblockMatchingHelper.isMatch(
            candidateTitle: "晴天 (翻唱)",
            candidateArtist: "某翻唱",
            candidateDurationSec: 269,
            targetTitle: "晴天",
            targetArtist: "周杰伦",
            targetDurationSec: 269
        ))
        #expect(!UnblockMatchingHelper.isMatch(
            candidateTitle: "晴天 (伴奏)",
            candidateArtist: "周杰伦",
            candidateDurationSec: 269,
            targetTitle: "晴天",
            targetArtist: "周杰伦",
            targetDurationSec: 269
        ))
        #expect(!UnblockMatchingHelper.isMatch(
            candidateTitle: "晴天",
            candidateArtist: "周杰伦",
            candidateDurationSec: 30,
            targetTitle: "晴天",
            targetArtist: "周杰伦",
            targetDurationSec: 269
        ))
    }

    @Test func freeTimeTrialPrivilegeDetection() {
        let response = APIResponse(
            status: 200,
            body: [
                "code": 200,
                "data": [
                    [
                        "id": 186016,
                        "url": "https://example.com/trial.mp3",
                        "freeTimeTrialPrivilege": [
                            "resConsumable": false,
                            "userConsumable": false,
                            "type": 1,
                            "remainTime": 30
                        ]
                    ]
                ]
            ],
            cookies: []
        )

        let info = NCMService.extractPlayInfo(from: response)
        #expect(info != nil)
        #expect(info?.isFreeTrial == true)
        #expect(info?.freeTrialSeconds == 30)
    }

    @Test func themeManagerPersistsFreshThemesAndAppearance() {
        let suiteName = "glMusic.ThemeManagerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(AppColorTheme.allCases.count == 6)

        let manager = ThemeManager(defaults: defaults)
        #expect(manager.currentTheme == .oceanMint)
        #expect(manager.appearanceMode == .system)

        manager.currentTheme = .lavender
        manager.appearanceMode = .light

        let reloaded = ThemeManager(defaults: defaults)
        #expect(reloaded.currentTheme == .lavender)
        #expect(reloaded.appearanceMode == .light)
        #expect(AppAppearanceMode.light.colorScheme == .light)
        #expect(AppAppearanceMode.dark.colorScheme == .dark)
        #expect(AppAppearanceMode.system.colorScheme == nil)
    }

    @Test func downloadAudioExtensionAndSyncLifecycle() throws {
        #expect(LocalMusicStorage.resolveAudioExtension(
            suggestedFilename: "晴天.flac",
            mimeType: "audio/mpeg",
            sourceURL: URL(string: "https://example.com/track")!
        ) == "flac")
        #expect(LocalMusicStorage.resolveAudioExtension(
            suggestedFilename: nil,
            mimeType: "audio/mp4",
            sourceURL: URL(string: "https://example.com/stream")!
        ) == "m4a")
        #expect(LocalMusicStorage.resolveAudioExtension(
            suggestedFilename: nil,
            mimeType: nil,
            sourceURL: URL(string: "https://example.com/song.mp3?token=1")!
        ) == "mp3")

        let schema = Schema([LocalTrack.self, CustomPlaylist.self, SavedPlaylistSong.self, SavedOnlinePlaylist.self, SavedAlbum.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let context = ModelContext(container)

        let fileName = "test_dl_\(UUID().uuidString).mp3"
        let fileURL = LocalMusicStorage.fileURL(for: fileName)
        try Data([0x49, 0x44, 0x33]).write(to: fileURL)
        defer { LocalMusicStorage.removeAudioFile(named: fileName) }

        let track = LocalTrack(
            title: "七里香",
            artist: "周杰伦",
            album: "七里香",
            durationSeconds: 299,
            fileName: fileName,
            sourceSongId: 186016,
            downloadedQuality: "极高"
        )
        context.insert(track)
        try context.save()

        let suiteName = "glMusic.DownloadTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = SongDownloadManager(defaults: defaults)
        manager.syncWithModelContext(context)

        let onlineSong = NCMSong(id: 186016, name: "七里香", artistsText: "周杰伦", albumName: "七里香")
        #expect(manager.isDownloaded(onlineSong))
        #expect(manager.state(for: onlineSong) == .downloaded)
        #expect(manager.localFileURL(forSongId: 186016)?.lastPathComponent == fileName)

        manager.deleteDownload(songId: 186016, modelContext: context)
        #expect(!manager.isDownloaded(onlineSong))
        #expect(manager.state(for: onlineSong) == .idle)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))
    }

    @Test func downloadedAndLocalTrackLyricsCacheAndMatching() throws {
        let fileName = "test_lyric_\(UUID().uuidString).mp3"
        let audioURL = LocalMusicStorage.fileURL(for: fileName)
        try Data([0x49, 0x44, 0x33]).write(to: audioURL)
        defer { LocalMusicStorage.removeAudioFile(named: fileName) }

        let downloadedTrack = LocalTrack(
            title: "在海边",
            artist: "陈默",
            album: "海风",
            durationSeconds: 276,
            fileName: fileName,
            sourceSongId: 998877
        )
        let playableDownloaded = downloadedTrack.toPlayableSong()
        #expect(playableDownloaded.id < 0)
        #expect(playableDownloaded.isLocal)
        #expect(playableDownloaded.sourceSongId == 998877)
        #expect(playableDownloaded.onlineSongId == 998877)

        let importedTrack = LocalTrack(
            title: "晴天",
            artist: "周杰伦",
            durationSeconds: 269,
            fileName: "local_only.mp3"
        )
        #expect(importedTrack.toPlayableSong().onlineSongId == nil)

        let rawLyrics = NCMRawLyrics(
            lrc: "[00:05.00]天边的光落在肩上\n[00:12.00]沿着海岸慢慢走",
            tlyric: "[00:05.00]Light falls on my shoulder"
        )
        LocalMusicStorage.saveCachedLyrics(rawLyrics, forAudioFileName: fileName)

        let loaded = LocalMusicStorage.loadCachedLyrics(forAudioFileName: fileName)
        #expect(loaded?.isTimeSynced == true)
        #expect(loaded?.lines.count == 2)
        #expect(loaded?.lines.first?.text == "天边的光落在肩上")
        #expect(loaded?.lines.first?.translation == "Light falls on my shoulder")

        LocalMusicStorage.removeAudioFile(named: fileName)
        #expect(LocalMusicStorage.loadCachedLyrics(forAudioFileName: fileName) == nil)

        let candidates = [
            NCMSong(id: 101, name: "晴天 (Live)", artistsText: "翻唱歌手", albumName: "", durationMs: 320_000),
            NCMSong(id: 102, name: "晴天", artistsText: "周杰伦", albumName: "叶惠美", durationMs: 269_000),
            NCMSong(id: 103, name: "完全不同的歌", artistsText: "其他", albumName: "", durationMs: 200_000),
        ]
        let matched = NCMLyricParser.pickBestMatchingSong(
            forTitle: "晴天 (FLAC)",
            artist: "周杰伦",
            durationMs: 268_000,
            from: candidates
        )
        #expect(matched?.id == 102)

        let unmatched = NCMLyricParser.pickBestMatchingSong(
            forTitle: "录音备忘录_2026",
            artist: "未知歌手",
            durationMs: 42_000,
            from: candidates
        )
        #expect(unmatched == nil)
    }

    @Test func unblockPriorityAndMacAlignedHelpers() {
        #expect(NCMService.unblockQualityString(for: .standard) == "128")
        #expect(NCMService.unblockQualityString(for: .exhigh) == "320")
        #expect(NCMService.unblockQualityString(for: .lossless) == "flac")
        #expect(NCMService.unblockQualityString(for: .hires) == "999")

        #expect(NCMService.isPlayableRemoteURL("https://api.qlm.org.cn/song.mp3"))
        #expect(NCMService.isPlayableRemoteURL("http://cdn.example.com/a.flac"))
        #expect(!NCMService.isPlayableRemoteURL(""))
        #expect(!NCMService.isPlayableRemoteURL("file:///tmp/a.mp3"))

        #expect(NCMService.normalizeAudioURL("http://m701.music.126.net/a.mp3")?.absoluteString == "https://m701.music.126.net/a.mp3")
        #expect(NCMService.normalizeAudioURL("http://cdn.example.com/a.mp3")?.absoluteString == "http://cdn.example.com/a.mp3")

        let service = NCMService(client: NCMClient())
        let names = service.activeUnblockSourceNames
        if let qlmIdx = names.firstIndex(of: "七零喵"),
           let gdIdx = names.firstIndex(of: "GD音乐台"),
           let kuwoIdx = names.firstIndex(of: "酷我智能匹配") {
            #expect(qlmIdx < gdIdx)
            #expect(gdIdx < kuwoIdx)
        }
    }
}
