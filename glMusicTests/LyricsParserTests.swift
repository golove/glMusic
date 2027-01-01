import XCTest
import Metal
import zlib
@testable import glMusic

final class LyricsParserTests: XCTestCase {

    @MainActor
    func testStandardLrcParsing() {
        let lrcContent = """
        [00:01.00]第一行歌词
        [00:05.50]第二行歌词
        [00:10.123]第三行歌词带毫秒
        """

        let lines = LyricsService.shared.parseLRC(lrc: lrcContent, translation: nil)
        XCTAssertEqual(lines.count, 3)

        XCTAssertEqual(lines[0].time, 1.0, accuracy: 0.01)
        XCTAssertEqual(lines[0].text, "第一行歌词")

        XCTAssertEqual(lines[1].time, 5.5, accuracy: 0.01)
        XCTAssertEqual(lines[1].text, "第二行歌词")

        XCTAssertEqual(lines[2].time, 10.123, accuracy: 0.01)
        XCTAssertEqual(lines[2].text, "第三行歌词带毫秒")
    }

    @MainActor
    func testLrcTranslationAttachment() {
        let lrcContent = """
        [00:02.00]Hello world
        [00:06.00]Good morning
        """

        let transContent = """
        [00:02.00]你好世界
        [00:06.02]早上好
        """

        let lines = LyricsService.shared.parseLRC(lrc: lrcContent, translation: transContent)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].translation, "你好世界")
        XCTAssertEqual(lines[1].translation, "早上好")
    }

    @MainActor
    func testYrcWordLevelParsing() {
        let yrcContent = """
        [1000,3000](1000,500)你(1500,500)好(2000,2000)世界
        """

        let lines = LyricsService.shared.parseYRC(yrc: yrcContent, translation: nil)
        XCTAssertEqual(lines.count, 1)

        let line = lines[0]
        XCTAssertEqual(line.time, 1.0, accuracy: 0.01)
        XCTAssertEqual(line.duration, 3.0, accuracy: 0.01)
        XCTAssertEqual(line.text, "你好世界")
        XCTAssertEqual(line.words.count, 3)

        XCTAssertEqual(line.words[0].text, "你")
        XCTAssertEqual(line.words[0].time, 1.0, accuracy: 0.01)
        XCTAssertEqual(line.words[0].duration, 0.5, accuracy: 0.01)

        XCTAssertEqual(line.words[1].text, "好")
        XCTAssertEqual(line.words[1].time, 1.5, accuracy: 0.01)
        XCTAssertEqual(line.words[1].duration, 0.5, accuracy: 0.01)
    }

    @MainActor
    func testYrcLiteralParenthesesPreserved() {
        let yrcContent = "[2000,3000](2000,600)Hello (2600,1200)(Ooh)(3800,600) yeah"
        let lines = LyricsService.shared.parseYRC(yrc: yrcContent, translation: nil)
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].text, "Hello (Ooh) yeah")
        XCTAssertEqual(lines[0].words.count, 3)
        XCTAssertEqual(lines[0].words[1].text, "(Ooh)")
    }

    @MainActor
    func testYrcTrailingOffsetApplied() {
        let yrcContent = """
        [1000,3000](1000,500)你(1500,500)好
        [offset:500]
        """
        let lines = LyricsService.shared.parseYRC(yrc: yrcContent, translation: nil)
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].time, 1.5, accuracy: 0.01)
        XCTAssertEqual(lines[0].words[0].time, 1.5, accuracy: 0.01)
        XCTAssertEqual(lines[0].words[1].time, 2.0, accuracy: 0.01)
    }

    @MainActor
    func testFindLyricIndex() {
        let lines = [
            LyricLine(time: 2.0, text: "Line 1"),
            LyricLine(time: 5.0, text: "Line 2"),
            LyricLine(time: 9.0, text: "Line 3")
        ]

        XCTAssertEqual(LyricsService.shared.findLyricIndex(at: 0.5, in: lines, currentIndex: 0), 0)
        XCTAssertEqual(LyricsService.shared.findLyricIndex(at: 2.5, in: lines, currentIndex: 0), 0)
        XCTAssertEqual(LyricsService.shared.findLyricIndex(at: 5.5, in: lines, currentIndex: 0), 1)
        XCTAssertEqual(LyricsService.shared.findLyricIndex(at: 12.0, in: lines, currentIndex: 1), 2)
    }

    func testLineLevelLyricHighlightsWholeLineWithoutFakeSweep() {
        let line = LyricLine(time: 5.0, text: "行级歌词", duration: 4.0)
        XCTAssertFalse(line.isWordSynced)
        XCTAssertEqual(line.progress(at: 4.9), 0.0, accuracy: 0.001)
        XCTAssertEqual(line.progress(at: 5.0), 1.0, accuracy: 0.001)
        XCTAssertEqual(line.progress(at: 6.0), 1.0, accuracy: 0.001)
        XCTAssertEqual(line.progress(at: 8.9), 1.0, accuracy: 0.001)
    }

    @MainActor
    func testWordSyncedLyricStillSweeps() {
        let yrcContent = "[1000,3000](1000,500)你(1500,500)好(2000,2000)世界"
        let lines = LyricsService.shared.parseYRC(yrc: yrcContent, translation: nil)
        XCTAssertEqual(lines.count, 1)
        let line = lines[0]
        XCTAssertTrue(line.isWordSynced)
        let mid = line.progress(at: 1.25)
        XCTAssertGreaterThan(mid, 0.0)
        XCTAssertLessThan(mid, 1.0)
        XCTAssertEqual(line.progress(at: 4.0), 1.0, accuracy: 0.001)
    }

    @MainActor
    func testLrcOffsetParsing() {
        let lrcContent = """
        [offset:500]
        [00:01.00]第一行歌词
        [00:05.50]第二行歌词
        """

        let lines = LyricsService.shared.parseLRC(lrc: lrcContent, translation: nil)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].time, 1.5, accuracy: 0.01)
        XCTAssertEqual(lines[1].time, 6.0, accuracy: 0.01)
    }

    @MainActor
    func testYrcOffsetParsing() {
        let yrcContent = """
        [offset:-200]
        [1000,3000](1000,500)你(1500,500)好(2000,2000)世界
        """

        let lines = LyricsService.shared.parseYRC(yrc: yrcContent, translation: nil)
        XCTAssertEqual(lines.count, 1)

        let line = lines[0]
        XCTAssertEqual(line.time, 0.8, accuracy: 0.01)
        XCTAssertEqual(line.words.count, 3)
        XCTAssertEqual(line.words[0].time, 0.8, accuracy: 0.01)
        XCTAssertEqual(line.words[1].time, 1.3, accuracy: 0.01)
    }

    @MainActor
    func testLrcMultipleTimestampsPerLine() {
        let lrcContent = "[00:10.00][00:40.00]副歌重复"
        let lines = LyricsService.shared.parseLRC(lrc: lrcContent, translation: nil)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].time, 10.0, accuracy: 0.01)
        XCTAssertEqual(lines[0].text, "副歌重复")
        XCTAssertEqual(lines[1].time, 40.0, accuracy: 0.01)
        XCTAssertEqual(lines[1].text, "副歌重复")
    }

    @MainActor
    func testEnhancedLrcWordParsing() {
        let lrcContent = """
        [00:12.00]<00:12.00>Hello <00:12.60>world <00:13.20>today
        [00:15.00]Next line
        """
        let lines = LyricsService.shared.parseLRC(lrc: lrcContent, translation: nil)
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].isWordSynced)
        XCTAssertEqual(lines[0].text, "Hello world today")
        XCTAssertEqual(lines[0].words.count, 3)
        XCTAssertEqual(lines[0].words[0].time, 12.0, accuracy: 0.01)
        XCTAssertEqual(lines[0].words[0].duration, 0.6, accuracy: 0.01)
        XCTAssertEqual(lines[0].words[1].time, 12.6, accuracy: 0.01)
        XCTAssertFalse(lines[1].isWordSynced)
    }

    @MainActor
    func testKLyricRelativeAndAbsoluteParsing() {
        let relative = "[00:10.00](0,500)星(500,500)光"
        let relLines = LyricsService.shared.parseKLyric(klyric: relative, translation: nil)
        XCTAssertEqual(relLines.count, 1)
        XCTAssertEqual(relLines[0].words.count, 2)
        XCTAssertEqual(relLines[0].words[0].time, 10.0, accuracy: 0.01)
        XCTAssertEqual(relLines[0].words[1].time, 10.5, accuracy: 0.01)

        let absolute = "[10000,1500](10000,500,0)晚(10500,1000,0)风"
        let absLines = LyricsService.shared.parseKLyric(klyric: absolute, translation: nil)
        XCTAssertEqual(absLines.count, 1)
        XCTAssertEqual(absLines[0].words[0].time, 10.0, accuracy: 0.01)
        XCTAssertEqual(absLines[0].words[1].time, 10.5, accuracy: 0.01)
    }

    func testKRCDecryptionAndEmbeddedLanguageParsing() {
        let langJSON = #"{"content":[{"type":0,"lyricContent":[["shi","jie"]]},{"type":1,"lyricContent":[["World"]]}]}"#
        let langB64 = Data(langJSON.utf8).base64EncodedString()
        let krcPlain = """
        [offset:0]
        [language:\(langB64)]
        [1000,2000]<0,800,0>世<800,1200,0>界
        """

        // 使用 zlib 压缩 + 固定密钥 XOR + "krc1" 头构造合法测试字节流
        let compressed = Self.zlibCompress(Data(krcPlain.utf8))
        let key: [UInt8] = [
            0x40, 0x47, 0x61, 0x77, 0x5E, 0x32, 0x74, 0x47,
            0x51, 0x36, 0x31, 0x2D, 0xCE, 0xD2, 0x6E, 0x69
        ]
        var encoded = Data([0x6B, 0x72, 0x63, 0x31])
        for (idx, byte) in compressed.enumerated() {
            encoded.append(byte ^ key[idx % key.count])
        }

        guard let decrypted = LyricsService.shared.decryptKRC(encoded) else {
            XCTFail("KRC decrypt failed")
            return
        }
        let parsed = LyricsService.shared.parseKRCWithMetadata(krc: decrypted, translation: nil, romanization: nil)
        XCTAssertEqual(parsed.lines.count, 1)
        XCTAssertEqual(parsed.lines[0].text, "世界")
        XCTAssertEqual(parsed.lines[0].words.count, 2)
        XCTAssertEqual(parsed.lines[0].words[0].time, 1.0, accuracy: 0.01)
        XCTAssertEqual(parsed.lines[0].words[1].time, 1.8, accuracy: 0.01)
        XCTAssertEqual(parsed.lines[0].translation, "World")
        XCTAssertEqual(parsed.lines[0].romanization, "shijie")
    }

    func testSerializeToYRCRoundTrip() {
        let original = [
            LyricLine(
                time: 2.0,
                text: "你好世界",
                duration: 3.0,
                words: [
                    LyricWord(time: 2.0, duration: 0.5, text: "你"),
                    LyricWord(time: 2.5, duration: 0.5, text: "好"),
                    LyricWord(time: 3.0, duration: 2.0, text: "世界")
                ]
            )
        ]
        let serialized = LyricsService.shared.serializeToYRC(original)
        XCTAssertTrue(LyricsService.shared.looksLikeYRC(serialized))
        let reparsed = LyricsService.shared.parseYRC(yrc: serialized, translation: nil)
        XCTAssertEqual(reparsed.count, 1)
        XCTAssertEqual(reparsed[0].text, "你好世界")
        XCTAssertEqual(reparsed[0].time, 2.0, accuracy: 0.01)
        XCTAssertEqual(reparsed[0].words.count, 3)
        XCTAssertEqual(reparsed[0].words[2].duration, 2.0, accuracy: 0.01)
    }

    func testLyricsMatchScorerFiltersVersionsAndDurations() {
        let exact = LyricsMatchScorer.scoreCandidate(
            targetTitle: "世界赠予我的",
            targetArtist: "王菲",
            targetDurationMs: 244_000,
            candidateTitle: "世界赠予我的",
            candidateArtist: "王菲",
            candidateDurationMs: 244_500
        )
        XCTAssertGreaterThan(exact, 0.9)

        let djVersion = LyricsMatchScorer.scoreCandidate(
            targetTitle: "世界赠予我的",
            targetArtist: "王菲",
            targetDurationMs: 244_000,
            candidateTitle: "世界赠予我的 (DJ版)",
            candidateArtist: "王菲",
            candidateDurationMs: 244_000
        )
        XCTAssertEqual(djVersion, 0)

        let liveVersion = LyricsMatchScorer.scoreCandidate(
            targetTitle: "世界赠予我的",
            targetArtist: "王菲",
            targetDurationMs: 244_000,
            candidateTitle: "世界赠予我的 (Live)",
            candidateArtist: "王菲",
            candidateDurationMs: 244_000
        )
        XCTAssertEqual(liveVersion, 0)

        let badDuration = LyricsMatchScorer.scoreCandidate(
            targetTitle: "世界赠予我的",
            targetArtist: "王菲",
            targetDurationMs: 244_000,
            candidateTitle: "世界赠予我的",
            candidateArtist: "王菲",
            candidateDurationMs: 180_000
        )
        XCTAssertEqual(badDuration, 0)
    }

    func testLyricTextOverlapRatio() {
        let ref = [
            LyricLine(time: 1, text: "有人放烟花 有人追晚风"),
            LyricLine(time: 5, text: "借一缕时光 捧一片星空")
        ]
        let matching = [
            LyricLine(time: 1, text: "有人放烟花 有人追晚风"),
            LyricLine(time: 5, text: "借一缕时光 捧一片星空")
        ]
        let unrelated = [
            LyricLine(time: 1, text: "晴天雨天微风吹过校园"),
            LyricLine(time: 5, text: "故事的小黄花从出生飘着")
        ]
        XCTAssertGreaterThan(LyricsMatchScorer.lyricTextOverlapRatio(reference: ref, candidate: matching), 0.9)
        XCTAssertLessThan(LyricsMatchScorer.lyricTextOverlapRatio(reference: ref, candidate: unrelated), 0.2)
    }

    @MainActor
    func testDownloadManagerLocalLyricFileURLs() {
        let manager = DownloadManager.shared
        let testId = 999_888_777
        let song = DownloadedSong(
            id: testId,
            name: "测试曲目",
            artist: "测试歌手",
            album: "测试专辑",
            coverUrl: nil,
            durationMs: 200_000,
            fileName: "\(testId).flac",
            localCoverName: nil,
            localLyricName: "\(testId)_test.lrc",
            fileSize: 1024,
            downloadedAt: Date()
        )
        manager.upsertDownloadedSong(song)
        defer { manager.removeDownloadedSong(id: testId) }

        let files = manager.localLyricFileURLs(for: testId)
        XCTAssertEqual(files.yrcURL?.lastPathComponent, "\(testId).yrc")
        XCTAssertEqual(files.lrcURL?.lastPathComponent, "\(testId)_test.lrc")
        XCTAssertEqual(files.translationURL?.lastPathComponent, "\(testId)_trans.lrc")
        XCTAssertEqual(files.romanizationURL?.lastPathComponent, "\(testId)_roma.lrc")
    }

    private static func zlibCompress(_ input: Data) -> Data {
        var destLen = compressBound(uLong(input.count))
        var dest = Data(count: Int(destLen))
        let status = input.withUnsafeBytes { src in
            dest.withUnsafeMutableBytes { dst in
                compress(
                    dst.bindMemory(to: Bytef.self).baseAddress,
                    &destLen,
                    src.bindMemory(to: Bytef.self).baseAddress,
                    uLong(input.count)
                )
            }
        }
        precondition(status == Z_OK, "zlib compress failed with status \(status)")
        dest.count = Int(destLen)
        return dest
    }

    @MainActor
    func testKaraokeWaterWaveShaderAndUniformLayout() throws {
        XCTAssertEqual(MemoryLayout<WaterWaveRowUniform>.stride, 48)
        XCTAssertEqual(MemoryLayout<WaterWaveUniforms>.stride, 448)

        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("No Metal device available in test environment")
        }
        XCTAssertNotNil(KaraokeWaterWaveMetalPipeline.shared, "Inline MSL water-wave shader must compile cleanly")
    }

    func testNegativeCacheAndLRUEviction() async {
        let service = LyricsService.shared
        let baseId = -900_000_000
        let total = LyricsService.maxCachedSongs
        defer {
            for i in 0...(total + 5) {
                service.removeCachedPayload(for: baseId - i)
            }
        }

        let nonePayload = ResolvedLyricsPayload(
            yrc: nil,
            lrc: nil,
            translation: nil,
            romanization: nil,
            source: .none,
            lines: []
        )
        service.storeCachedPayload(nonePayload, for: baseId)
        let fetched = await service.fetchLyrics(
            for: LyricTrackContext(songId: baseId, title: "", artist: "", durationMs: 0),
            forceRefresh: false
        )
        XCTAssertEqual(fetched.source, .none)
        XCTAssertEqual(fetched.lines.count, 1)

        // Fill cache to capacity, touch baseId to promote it, then insert one more entry
        for i in 1..<total {
            service.storeCachedPayload(nonePayload, for: baseId - i)
        }
        XCTAssertNotNil(service.cachedPayload(for: baseId), "Touching baseId should promote it in LRU")
        service.storeCachedPayload(nonePayload, for: baseId - total)

        XCTAssertNotNil(service.cachedPayload(for: baseId), "Most recently accessed entry must survive LRU eviction")
        XCTAssertNil(service.cachedPayload(for: baseId - 1), "Least recently used entry must be evicted")
    }

    func testAttachTimedMetadataRoundsTimestamps() {
        var lines = [LyricLine(time: 1.06, text: "hello")]
        LyricsService.shared.attachTranslation(to: &lines, translation: "[00:01.10]你好")
        XCTAssertEqual(lines[0].translation, "你好")
    }
}
