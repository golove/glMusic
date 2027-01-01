//
//  PrivateLibraryTests.swift
//  glMusicTests
//
//  Created by go love on 12/28/26.
//

import XCTest
@testable import glMusic

final class PrivateLibraryTests: XCTestCase {

    private let testServerURL = "http://localhost:4533"

    func testSubsonicAuthTokenAndEndpointURLConstruction() {
        let client = SubsonicClient(
            baseURL: testServerURL + "/",
            username: "tester",
            password: "secret"
        )
        let url = client.endpointURL(
            path: "ping.view",
            extraItems: [URLQueryItem(name: "extra", value: "1")],
            salt: "abc123"
        )
        XCTAssertNotNil(url)
        let components = URLComponents(url: url!, resolvingAgainstBaseURL: false)
        XCTAssertEqual(components?.path, "/rest/ping.view")

        let queryMap = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(queryMap["u"], "tester")
        XCTAssertEqual(queryMap["s"], "abc123")
        XCTAssertEqual(queryMap["t"], SubsonicClient.md5Hex(of: "secretabc123"))
        XCTAssertEqual(queryMap["v"], SubsonicClient.apiVersion)
        XCTAssertEqual(queryMap["c"], SubsonicClient.clientName)
        XCTAssertEqual(queryMap["f"], "json")
        XCTAssertEqual(queryMap["extra"], "1")
    }

    func testSubsonicEnvelopeParsingSuccessAndError() throws {
        let okJSON = """
        {
          "subsonic-response": {
            "status": "ok",
            "version": "1.16.1",
            "type": "navidrome",
            "serverVersion": "0.53.0"
          }
        }
        """.data(using: .utf8)!
        let env = try SubsonicClient.parseSubsonicEnvelope(from: okJSON)
        XCTAssertEqual(env["type"] as? String, "navidrome")

        let failJSON = """
        {
          "subsonic-response": {
            "status": "failed",
            "version": "1.16.1",
            "error": { "code": 40, "message": "Wrong username or password" }
          }
        }
        """.data(using: .utf8)!
        XCTAssertThrowsError(try SubsonicClient.parseSubsonicEnvelope(from: failJSON)) { error in
            XCTAssertEqual(error as? PrivateLibraryError, .serverError(code: 40, message: "Wrong username or password"))
        }
    }

    func testDeterministicSongIdAndPlaybackBridge() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("glMusic_private_lib_test_\(UUID().uuidString)", isDirectory: true)
        let storageFile = tempDir.appendingPathComponent("servers.json")
        let suiteName = "com.glmusic.tests.private.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let manager = await MainActor.run {
            PrivateLibraryManager(storageFileURL: storageFile, defaults: defaults)
        }

        let server = PrivateLibraryServerConfig(
            name: "Home Navidrome",
            baseURL: testServerURL,
            username: "admin"
        )
        let client = SubsonicClient(baseURL: server.baseURL, username: server.username, password: "pw")
        let track = PrivateTrack(
            id: "tr-001",
            title: "Track One",
            artist: "Artist A",
            album: "Album X",
            albumId: "al-1",
            artistId: "ar-1",
            coverArtId: "cov-1",
            durationSec: 215,
            bitRateKbps: 980,
            suffix: "flac",
            trackNumber: 1,
            sizeBytes: 25_000_000
        )

        let id1 = PrivateLibraryManager.deterministicSongId(serverId: server.id, trackId: track.id)
        let id2 = PrivateLibraryManager.deterministicSongId(serverId: server.id, trackId: track.id)
        XCTAssertEqual(id1, id2)
        XCTAssertLessThan(id1, PrivateLibraryManager.songIdNamespaceBase)

        let apiSong = await MainActor.run {
            manager.makeAPISong(from: track, server: server, client: client)
        }
        XCTAssertEqual(apiSong.id, id1)
        XCTAssertEqual(apiSong.name, "Track One")
        XCTAssertEqual(apiSong.qualityLabel, "无损")

        let resolvedLossless = manager.resolvePlaybackSource(for: apiSong.id, quality: "lossless")
        XCTAssertNotNil(resolvedLossless)
        XCTAssertEqual(resolvedLossless?.spec.format, "FLAC")
        XCTAssertEqual(resolvedLossless?.spec.sourceName, "Home Navidrome")
        XCTAssertFalse(resolvedLossless?.url.absoluteString.contains("maxBitRate") ?? true)

        let resolvedStandard = manager.resolvePlaybackSource(for: apiSong.id, quality: "standard")
        XCTAssertTrue(resolvedStandard?.url.absoluteString.contains("maxBitRate=128") ?? false)
    }

    func testActiveClientCacheReuseStableCoverURLAndDisjointLocalIds() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("glMusic_private_cache_test_\(UUID().uuidString)", isDirectory: true)
        let storageFile = tempDir.appendingPathComponent("servers.json")
        let suiteName = "com.glmusic.tests.private.cache.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let manager = await MainActor.run {
            PrivateLibraryManager(storageFileURL: storageFile, defaults: defaults)
        }
        let saved = try await MainActor.run {
            try manager.saveServer(
                name: "Cache Test",
                baseURL: testServerURL,
                username: "tester",
                password: "pw-\(UUID().uuidString)"
            )
        }
        defer {
            Task { @MainActor in manager.removeServer(id: saved.id) }
        }

        let (c1, c2) = await MainActor.run { (manager.activeClient(), manager.activeClient()) }
        XCTAssertNotNil(c1)
        XCTAssertTrue(c1 === c2, "activeClient() should reuse cached SubsonicClient instance")

        let u1 = c1?.coverArtURL(for: "cov-42", size: 320)?.absoluteString
        let u2 = c1?.coverArtURL(for: "cov-42", size: 320)?.absoluteString
        XCTAssertNotNil(u1)
        XCTAssertEqual(u1, u2, "coverArtURL should remain stable within a client session")

        let urlSaltA = "http://localhost:4533/rest/getCoverArt.view?u=tester&t=aaa&s=111&id=cov-42&size=320"
        let urlSaltB = "http://localhost:4533/rest/getCoverArt.view?id=cov-42&size=320&u=tester&t=bbb&s=222"
        XCTAssertEqual(
            ImagePipelineManager.cacheKey(for: urlSaltA, targetSize: 170, scale: 2.0),
            ImagePipelineManager.cacheKey(for: urlSaltB, targetSize: 170, scale: 2.0),
            "ImagePipelineManager.cacheKey must ignore ephemeral Subsonic t/s params"
        )

        for i in 0..<200 {
            let localId = DownloadManager.generateLocalSongId(for: "track_\(i).flac")
            XCTAssertGreaterThan(localId, PrivateLibraryManager.songIdNamespaceBase)
            XCTAssertLessThan(localId, 0)
        }
    }
}
