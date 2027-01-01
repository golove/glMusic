//
//  AudioSourceResilienceAndSubscriptionTests.swift
//  glMusicTests
//
//  Created by go love on 12/28/26.
//

import XCTest
@preconcurrency import NeteaseCloudMusicAPI
@testable import glMusic

final class AudioSourceResilienceAndSubscriptionTests: XCTestCase {

    // MARK: - Mock Unblock Source

    private final class StubUnblockSource: NCMUnblockSource, @unchecked Sendable {
        let name: String
        let sourceType: UnblockSourceType = .httpUrl
        var callCount = 0
        var delaySeconds: TimeInterval = 0
        var resultToReturn: Result<UnblockResult, Error>

        init(name: String, result: Result<UnblockResult, Error>, delaySeconds: TimeInterval = 0) {
            self.name = name
            self.resultToReturn = result
            self.delaySeconds = delaySeconds
        }

        func match(id: Int, title: String?, artist: String?, quality: String) async throws -> UnblockResult {
            callCount += 1
            if delaySeconds > 0 {
                try await Task.sleep(for: .seconds(delaySeconds))
            }
            return try resultToReturn.get()
        }
    }

    // MARK: - Phase 1: Health Tracker & Circuit Breaker

    func testCircuitBreakerOpensAfterThresholdAndRecoversAfterCooldown() {
        let tracker = AudioSourceHealthTracker(failureThreshold: 2, cooldownDuration: 60)
        let id = UUID()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        XCTAssertFalse(tracker.shouldSkip(sourceId: id, now: t0))

        tracker.recordFailure(sourceId: id, reason: "timeout", now: t0)
        XCTAssertFalse(tracker.shouldSkip(sourceId: id, now: t0.addingTimeInterval(1)))
        XCTAssertEqual(tracker.record(for: id).consecutiveFailures, 1)

        tracker.recordFailure(sourceId: id, reason: "timeout", now: t0.addingTimeInterval(2))
        XCTAssertTrue(tracker.shouldSkip(sourceId: id, now: t0.addingTimeInterval(10)))
        XCTAssertFalse(tracker.shouldSkip(sourceId: id, now: t0.addingTimeInterval(65)))

        tracker.recordSuccess(sourceId: id, latencyMs: 42, now: t0.addingTimeInterval(66))
        let rec = tracker.record(for: id)
        XCTAssertEqual(rec.consecutiveFailures, 0)
        XCTAssertEqual(rec.status, .healthy(latencyMs: 42))
        XCTAssertNil(rec.cooldownUntil)
    }

    func testResilientSourceSkipsWhenCircuitOpenAndEnforcesTimeout() async {
        let tracker = AudioSourceHealthTracker(failureThreshold: 1, cooldownDuration: 60)
        let sourceId = UUID()
        let slowStub = StubUnblockSource(
            name: "SlowSource",
            result: .success(UnblockResult(url: "https://media.local/song.mp3", quality: "320", platform: "Slow")),
            delaySeconds: 1.5
        )
        let resilient = ResilientUnblockSource(
            sourceId: sourceId,
            inner: slowStub,
            tracker: tracker,
            timeoutSeconds: 0.25
        )

        do {
            _ = try await resilient.match(id: 1, title: "Test", artist: "Artist", quality: "320")
            XCTFail("Expected timeout error")
        } catch let error as AudioSourceHealthError {
            if case .timedOut = error {
                // Expected
            } else {
                XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }

        XCTAssertEqual(slowStub.callCount, 1)
        XCTAssertTrue(tracker.shouldSkip(sourceId: sourceId))

        // Second call should be short-circuited without invoking inner source
        do {
            _ = try await resilient.match(id: 1, title: "Test", artist: "Artist", quality: "320")
            XCTFail("Expected circuitOpen error")
        } catch let error as AudioSourceHealthError {
            if case .circuitOpen = error {
                // Expected
            } else {
                XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
        XCTAssertEqual(slowStub.callCount, 1)
    }

    // MARK: - Phase 2: Subscription Manifest Parsing & Merge

    func testParseManifestSupportsObjectAndArrayFormats() throws {
        let objectJSON = """
        {
          "name": "测试订阅",
          "version": "1",
          "sources": [
            { "name": "Match源", "type": "serverMatch", "url": "https://a.invalid" },
            { "name": "HTTP源", "type": "customHTTP", "url": "https://b.invalid/api", "template": "{baseURL}?id={id}" }
          ]
        }
        """.data(using: .utf8)!

        let parsedObj = try AudioSourceManager.parseManifest(from: objectJSON, fallbackName: "Fallback")
        XCTAssertEqual(parsedObj.name, "测试订阅")
        XCTAssertEqual(parsedObj.entries.count, 2)

        let arrayJSON = """
        [
          { "name": "Ncmget源", "type": "ncmget", "url": "https://c.invalid" }
        ]
        """.data(using: .utf8)!

        let parsedArr = try AudioSourceManager.parseManifest(from: arrayJSON, fallbackName: "Fallback")
        XCTAssertEqual(parsedArr.name, "Fallback")
        XCTAssertEqual(parsedArr.entries.count, 1)
    }

    func testMergeSubscriptionPreservesManualSourcesAndToggleState() {
        let subId = UUID()
        let manual = UnblockSourceConfig(
            id: UUID(),
            isEnabled: true,
            kind: .serverMatch(name: "我的本地服务", serverUrl: "http://127.0.0.1:3000")
        )
        let oldSubItem = UnblockSourceConfig(
            id: UUID(),
            isEnabled: false, // 用户手动关闭过
            kind: .serverMatch(name: "订阅源A", serverUrl: "https://a.invalid"),
            subscriptionId: subId
        )
        let existing = [manual, oldSubItem, .builtInGD]

        let newSubItemA = UnblockSourceConfig(
            id: UUID(),
            isEnabled: true,
            kind: .serverMatch(name: "订阅源A", serverUrl: "https://a.invalid"),
            subscriptionId: subId
        )
        let newSubItemB = UnblockSourceConfig(
            id: UUID(),
            isEnabled: true,
            kind: .customHTTP(name: "订阅源B", baseURL: "https://b.invalid/api", urlTemplate: nil),
            subscriptionId: subId
        )

        let merged = AudioSourceManager.mergedConfigs(
            existing: existing,
            incoming: [newSubItemA, newSubItemB],
            subscriptionId: subId
        )

        XCTAssertEqual(merged.count, 4)
        XCTAssertEqual(merged[0].id, manual.id)
        XCTAssertEqual(merged[1].subscriptionId, subId)
        XCTAssertFalse(merged[1].isEnabled, "应保留用户之前手动关闭的状态")
        XCTAssertEqual(merged[2].subscriptionId, subId)
        XCTAssertTrue(merged[2].isEnabled)
        XCTAssertEqual(merged[3].id, UnblockSourceConfig.builtInGDId)
    }

    func testURLSecurityHelpers() {
        XCTAssertTrue(AudioSourceManager.isHTTPS("https://secure.invalid/source.js"))
        XCTAssertFalse(AudioSourceManager.isHTTPS("http://plain.invalid/source.js"))
        XCTAssertTrue(AudioSourceManager.isLoopback("http://127.0.0.1:3000"))
        XCTAssertTrue(AudioSourceManager.isLoopback("http://localhost:4533"))
        XCTAssertFalse(AudioSourceManager.isLoopback("https://remote.invalid"))
    }

    private final class NonCooperativeBlockingSource: NCMUnblockSource, @unchecked Sendable {
        let name = "BlockingSource"
        let sourceType: UnblockSourceType = .jsScript
        let sleepSeconds: TimeInterval

        init(sleepSeconds: TimeInterval) {
            self.sleepSeconds = sleepSeconds
        }

        func match(id: Int, title: String?, artist: String?, quality: String) async throws -> UnblockResult {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    Thread.sleep(forTimeInterval: self.sleepSeconds)
                    continuation.resume(returning: UnblockResult(url: "https://late.invalid/song.mp3", quality: quality, platform: self.name))
                }
            }
        }
    }

    func testResilientSourceTimesOutPromptlyEvenWhenInnerIgnoresCancellation() async {
        let tracker = AudioSourceHealthTracker(failureThreshold: 2, cooldownDuration: 60)
        let sourceId = UUID()
        let blocking = NonCooperativeBlockingSource(sleepSeconds: 1.5)
        let resilient = ResilientUnblockSource(
            sourceId: sourceId,
            inner: blocking,
            tracker: tracker,
            timeoutSeconds: 0.2
        )

        let start = ContinuousClock.now
        do {
            _ = try await resilient.match(id: 99, title: "Slow", artist: "Artist", quality: "320")
            XCTFail("Expected timeout error")
        } catch let error as AudioSourceHealthError {
            if case .timedOut = error {
                // Expected
            } else {
                XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
        let elapsed = AudioSourceHealthTracker.elapsedMilliseconds(since: start)
        XCTAssertLessThan(elapsed, 800, "Timeout must return promptly without waiting for non-cooperative inner task")
    }
}
