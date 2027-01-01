import XCTest
import NeteaseCloudMusicAPI
@testable import glMusic

final class AudioSourceManagerTests: XCTestCase {

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suite = "glMusic.AudioSourceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (defaults, suite)
    }

    @MainActor
    func testDefaultsAndPersistenceRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("audio_source_tests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("audio_sources.json")
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let manager = AudioSourceManager(storageFileURL: fileURL, defaults: defaults, syncToNetwork: false)
        XCTAssertTrue(manager.autoUnblockEnabled)
        XCTAssertEqual(manager.sources.count, 3)
        XCTAssertEqual(manager.sources[0].displayName, "本地解灰")
        XCTAssertEqual(manager.sources[1].id, UnblockSourceConfig.builtInOIAPIId)
        XCTAssertEqual(manager.sources[1].displayName, "OIAPI 酷我".localized)
        XCTAssertEqual(manager.sources[2].id, UnblockSourceConfig.builtInGDId)
        XCTAssertEqual(manager.sources[2].displayName, "GD音乐台".localized)

        let added = try manager.addCustomHTTP(
            name: "测试源",
            baseURL: "https://example.com/api/",
            urlTemplate: "{baseURL}?id={id}&br={quality}"
        )
        XCTAssertEqual(manager.sources.count, 4)
        XCTAssertEqual(manager.sources[0].id, added.id) // 新增置于首位

        manager.autoUnblockEnabled = false

        let reloaded = AudioSourceManager(storageFileURL: fileURL, defaults: defaults, syncToNetwork: false)
        XCTAssertFalse(reloaded.autoUnblockEnabled)
        XCTAssertEqual(reloaded.sources.count, 4)
        XCTAssertEqual(reloaded.sources[0].displayName, "测试源")
        XCTAssertEqual(reloaded.sources[0].detailDescription, "{baseURL}?id={id}&br={quality}")
    }

    @MainActor
    func testURLValidationRejectsInvalidSchemes() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("audio_source_invalid_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let manager = AudioSourceManager(
            storageFileURL: tempDir.appendingPathComponent("audio_sources.json"),
            defaults: defaults,
            syncToNetwork: false
        )

        XCTAssertThrowsError(try manager.addCustomHTTP(name: "Bad", baseURL: "ftp://example.com/api")) { error in
            XCTAssertEqual(error as? AudioSourceError, .invalidURL)
        }
        XCTAssertThrowsError(try manager.addServerBackend(name: "Bad", serverUrl: "not a url", mode: .match)) { error in
            XCTAssertEqual(error as? AudioSourceError, .invalidURL)
        }
    }

    @MainActor
    func testImportJSScriptExtractsMetadataAndRejectsEmpty() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("audio_source_js_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let manager = AudioSourceManager(
            storageFileURL: tempDir.appendingPathComponent("audio_sources.json"),
            defaults: defaults,
            syncToNetwork: false
        )

        let emptyFile = tempDir.appendingPathComponent("empty.js")
        try "   \n ".write(to: emptyFile, atomically: true, encoding: .utf8)
        do {
            _ = try await manager.addJSScript(from: emptyFile)
            XCTFail("Expected emptyScript error")
        } catch let error as AudioSourceError {
            XCTAssertEqual(error, .emptyScript)
        }

        let validScript = """
        // @name 示例测试音源
        function getUrl(id, quality) {
            return { url: "https://example.com/" + id + ".mp3", quality: quality };
        }
        """
        let validFile = tempDir.appendingPathComponent("sample.js")
        try validScript.write(to: validFile, atomically: true, encoding: .utf8)

        let imported = try await manager.addJSScript(from: validFile)
        XCTAssertEqual(imported.displayName, "示例测试音源")
        XCTAssertEqual(manager.sources.first?.id, imported.id)

        let sdkManager = AudioSourceManager.buildSDKManager(from: manager.sources)
        XCTAssertEqual(sdkManager.sources.count, 4)
        XCTAssertEqual(sdkManager.sources.first?.name, "示例测试音源")

        manager.toggleSource(id: imported.id)
        let afterToggle = AudioSourceManager.buildSDKManager(from: manager.sources)
        XCTAssertEqual(afterToggle.sources.count, 3)
        XCTAssertEqual(afterToggle.sources.first?.name, "本地解灰")

        // Built-in source cannot be removed; custom source can
        manager.removeSource(id: UnblockSourceConfig.builtInGDId)
        manager.removeSource(id: UnblockSourceConfig.builtInOIAPIId)
        XCTAssertTrue(manager.sources.contains(where: { $0.id == UnblockSourceConfig.builtInGDId }))
        XCTAssertTrue(manager.sources.contains(where: { $0.id == UnblockSourceConfig.builtInOIAPIId }))

        manager.removeSource(id: imported.id)
        XCTAssertEqual(manager.sources.count, 3)
    }

    func testOIAPICandidateParsingAndBitrateFallback() throws {
        // 字符串 time 解析
        let strTimeJSON = """
        {"code":1,"data":{"song":"世界赠予我的","singer":"王菲","time":"244","url":"https://kw.example/song.m4a"}}
        """.data(using: .utf8)!
        let parsedStr = try XCTUnwrap(OIAPIUnblockSource.Candidate.parseCandidate(from: strTimeJSON))
        XCTAssertEqual(parsedStr.song, "世界赠予我的")
        XCTAssertEqual(parsedStr.singer, "王菲")
        XCTAssertEqual(parsedStr.durationSec, 244)
        XCTAssertEqual(parsedStr.url, "https://kw.example/song.m4a")

        // 整数 time 解析
        let intTimeJSON = """
        {"code":1,"data":{"song":"红豆","singer":"王菲","time":259,"url":"http://kw.example/hd.mp3"}}
        """.data(using: .utf8)!
        let parsedInt = try XCTUnwrap(OIAPIUnblockSource.Candidate.parseCandidate(from: intTimeJSON))
        XCTAssertEqual(parsedInt.durationSec, 259)

        // 列表 items + types 解析（还原《世界赠予我的》真实 6 项 types 结构）
        let searchListJSON = """
        {"code":1,"data":{"items":[
          {"song":"世界赠予我的","singer":"王菲","time":"244","types":[
            {"level":"ff","bitrate":"2000","format":"flac"},
            {"level":"p","bitrate":"192","format":"ogg"},
            {"level":"h","bitrate":"100","format":"ogg"},
            {"level":"p","bitrate":"320","format":"mp3"},
            {"level":"s","bitrate":"48","format":"aac"},
            {"level":"h","bitrate":"128","format":"mp3"}
          ]}
        ]}}
        """.data(using: .utf8)!
        let items = OIAPIUnblockSource.Candidate.parseSearchItems(from: searchListJSON)
        XCTAssertEqual(items.count, 1)
        let types = items[0].types
        XCTAssertEqual(types.count, 6)

        // 按真实 types 列表定位 1-based br 下标（绝不误选 48k AAC 的 5 或越界 7）
        XCTAssertEqual(OIAPIUnblockSource.preferredBitrateIndices(in: types, for: "flac"), [1, 4, nil])
        XCTAssertEqual(OIAPIUnblockSource.preferredBitrateIndices(in: types, for: "320"), [4, nil])
        XCTAssertEqual(OIAPIUnblockSource.preferredBitrateIndices(in: types, for: "128"), [6, nil])

        // HTTP 直链升级 HTTPS（规避 macOS ATS 拦截）
        XCTAssertEqual(
            OIAPIUnblockSource.normalizePlayableURL("http://kw-er.kuwo.cn/abc/track.mp3"),
            "https://kw-er.kuwo.cn/abc/track.mp3"
        )
        XCTAssertEqual(
            OIAPIUnblockSource.normalizePlayableURL("https://kw-er.kuwo.cn/abc/track.flac"),
            "https://kw-er.kuwo.cn/abc/track.flac"
        )

        // 老配置迁移：自动补入 OIAPI 酷我源，位于 GD 兜底源之前，不打乱用户置顶自定义源
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("oiapi_migrate_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("audio_sources.json")
        let customTop = UnblockSourceConfig(
            id: UUID(),
            isEnabled: true,
            kind: .customHTTP(name: "置顶源", baseURL: "https://top.example/api", urlTemplate: nil)
        )
        let legacyConfigs: [UnblockSourceConfig] = [customTop, .builtInQLM, .builtInGD]
        try JSONEncoder().encode(legacyConfigs).write(to: fileURL)

        let migrated = AudioSourceManager.loadConfigsSync(from: fileURL)
        XCTAssertEqual(migrated.count, 4)
        XCTAssertEqual(migrated[0].id, customTop.id)
        XCTAssertEqual(migrated[1].id, UnblockSourceConfig.builtInQLMId)
        XCTAssertEqual(migrated[2].id, UnblockSourceConfig.builtInOIAPIId)
        XCTAssertEqual(migrated[3].id, UnblockSourceConfig.builtInGDId)
    }

    func testRepairConvertsJSURLCustomHTTPToScriptSource() async {
        XCTAssertTrue(AudioSourceManager.isScriptURL("https://cdn.example.com/gh/a/b@master/six-v1.js"))
        XCTAssertFalse(AudioSourceManager.isScriptURL("https://example.com/api.php"))

        let jsID = UUID()
        let configs: [UnblockSourceConfig] = [
            UnblockSourceConfig(id: jsID, isEnabled: false,
                                kind: .customHTTP(name: "六合源", baseURL: "https://cdn.example.com/six.js", urlTemplate: nil)),
            UnblockSourceConfig(id: UUID(), isEnabled: true,
                                kind: .customHTTP(name: "API", baseURL: "https://example.com/api.php", urlTemplate: nil)),
            .builtInGD
        ]
        let repaired = await AudioSourceManager.repairedConfigs(configs) { _ in "// @name 六音\nfunction getUrl(){}" }
        XCTAssertEqual(repaired.count, 3)
        XCTAssertEqual(repaired[0].id, jsID)
        XCTAssertFalse(repaired[0].isEnabled)
        XCTAssertEqual(repaired[0].kind, .jsScript(name: "六合源", script: "// @name 六音\nfunction getUrl(){}"))
        XCTAssertEqual(repaired[1], configs[1])
        XCTAssertEqual(repaired[2], configs[2])

        let failed = await AudioSourceManager.repairedConfigs(configs) { _ in throw AudioSourceError.scriptDownloadFailed }
        XCTAssertEqual(failed, configs)
    }

    func testNetworkAPIHelperSpecsAndURLValidation() {
        XCTAssertTrue(NetworkManager.isPlayableRemoteURL("https://cdn.example.com/song.mp3"))
        XCTAssertFalse(NetworkManager.isPlayableRemoteURL("file:///tmp/song.mp3"))
        XCTAssertFalse(NetworkManager.isPlayableRemoteURL(""))

        let lossyMismatch = UnblockResult(
            url: "https://cdn.example.com/track.mp3?token=1",
            quality: "999",
            platform: "Custom"
        )
        let lossySpec = NetworkManager.specFromUnblockResult(lossyMismatch)
        XCTAssertEqual(lossySpec.level, "exhigh")
        XCTAssertEqual(lossySpec.format, "MP3")
        XCTAssertFalse(lossySpec.isTrial)
        XCTAssertEqual(lossySpec.sourceName, "Custom")

        let losslessResult = UnblockResult(
            url: "https://cdn.example.com/track.flac",
            quality: "flac",
            platform: "CustomFLAC"
        )
        let losslessSpec = NetworkManager.specFromUnblockResult(losslessResult)
        XCTAssertEqual(losslessSpec.level, "lossless")
        XCTAssertEqual(losslessSpec.format, "FLAC")
        XCTAssertFalse(losslessSpec.isTrial)
        XCTAssertEqual(losslessSpec.sourceName, "CustomFLAC")
    }
}
