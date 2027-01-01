//
//  AudioSourceHealthTracker.swift
//  glMusic
//
//  Created by go love on 12/28/26.
//

import Foundation
import os
@preconcurrency import NeteaseCloudMusicAPI

// MARK: - Health Status & Record Models

nonisolated enum AudioSourceHealthStatus: Equatable, Sendable {
    case unknown
    case checking
    case healthy(latencyMs: Int)
    case degraded(reason: String)
    case unreachable(reason: String)
}

nonisolated struct AudioSourceHealthRecord: Equatable, Sendable {
    var status: AudioSourceHealthStatus = .unknown
    var consecutiveFailures: Int = 0
    var cooldownUntil: Date? = nil
    var lastCheckedAt: Date? = nil
    var lastLatencyMs: Int? = nil

    func isInCooldown(now: Date = Date()) -> Bool {
        guard let cooldownUntil else { return false }
        return now < cooldownUntil
    }

    func remainingCooldownSeconds(now: Date = Date()) -> Int {
        guard let cooldownUntil, now < cooldownUntil else { return 0 }
        return max(1, Int(ceil(cooldownUntil.timeIntervalSince(now))))
    }
}

nonisolated enum AudioSourceHealthError: LocalizedError, Sendable {
    case circuitOpen(sourceName: String, remainingSeconds: Int)
    case timedOut(sourceName: String, seconds: TimeInterval)

    var errorDescription: String? {
        switch self {
        case .circuitOpen(let name, let sec):
            return "\(name) 熔断冷却中 (剩余 \(sec)s)"
        case .timedOut(let name, let sec):
            return "\(name) 响应超时 (\(String(format: "%.1f", sec))s)"
        }
    }
}

// MARK: - Thread-Safe Circuit Breaker & Health Tracker

nonisolated final class AudioSourceHealthTracker: @unchecked Sendable {
    static let shared = AudioSourceHealthTracker()

    let failureThreshold: Int
    let cooldownDuration: TimeInterval

    private let recordsLock = OSAllocatedUnfairLock<[UUID: AudioSourceHealthRecord]>(initialState: [:])
    private let changeHandlerLock = OSAllocatedUnfairLock<(@Sendable ([UUID: AudioSourceHealthRecord]) -> Void)?>(initialState: nil)

    init(failureThreshold: Int = 2, cooldownDuration: TimeInterval = 60) {
        self.failureThreshold = max(1, failureThreshold)
        self.cooldownDuration = max(1, cooldownDuration)
    }

    func setChangeHandler(_ handler: (@Sendable ([UUID: AudioSourceHealthRecord]) -> Void)?) {
        changeHandlerLock.withLock { $0 = handler }
    }

    func record(for sourceId: UUID) -> AudioSourceHealthRecord {
        recordsLock.withLock { $0[sourceId] ?? AudioSourceHealthRecord() }
    }

    func snapshot() -> [UUID: AudioSourceHealthRecord] {
        recordsLock.withLock { $0 }
    }

    func shouldSkip(sourceId: UUID, now: Date = Date()) -> Bool {
        recordsLock.withLock { records in
            records[sourceId]?.isInCooldown(now: now) ?? false
        }
    }

    func markChecking(sourceId: UUID) {
        let updated = recordsLock.withLock { records -> [UUID: AudioSourceHealthRecord] in
            var rec = records[sourceId] ?? AudioSourceHealthRecord()
            rec.status = .checking
            records[sourceId] = rec
            return records
        }
        notifyChange(updated)
    }

    func recordSuccess(sourceId: UUID, latencyMs: Int, now: Date = Date()) {
        let clampedMs = max(1, latencyMs)
        let updated = recordsLock.withLock { records -> [UUID: AudioSourceHealthRecord] in
            records[sourceId] = AudioSourceHealthRecord(
                status: .healthy(latencyMs: clampedMs),
                consecutiveFailures: 0,
                cooldownUntil: nil,
                lastCheckedAt: now,
                lastLatencyMs: clampedMs
            )
            return records
        }
        notifyChange(updated)
    }

    func recordFailure(
        sourceId: UUID,
        reason: String,
        isUnreachable: Bool = true,
        now: Date = Date()
    ) {
        let updated = recordsLock.withLock { records -> [UUID: AudioSourceHealthRecord] in
            var rec = records[sourceId] ?? AudioSourceHealthRecord()
            rec.lastCheckedAt = now
            if isUnreachable {
                rec.consecutiveFailures += 1
                if rec.consecutiveFailures >= failureThreshold {
                    rec.cooldownUntil = now.addingTimeInterval(cooldownDuration)
                }
                rec.status = .unreachable(reason: reason)
            } else {
                // 服务可达但单曲未命中/响应偏慢：仅标记 degraded，不触发熔断冷却
                rec.status = .degraded(reason: reason)
            }
            records[sourceId] = rec
            return records
        }
        notifyChange(updated)
    }

    func reset(sourceId: UUID) {
        let updated = recordsLock.withLock { records -> [UUID: AudioSourceHealthRecord] in
            records.removeValue(forKey: sourceId)
            return records
        }
        notifyChange(updated)
    }

    func resetAll() {
        let updated = recordsLock.withLock { records -> [UUID: AudioSourceHealthRecord] in
            records.removeAll()
            return records
        }
        notifyChange(updated)
    }

    private func notifyChange(_ snapshot: [UUID: AudioSourceHealthRecord]) {
        let handler = changeHandlerLock.withLock { $0 }
        handler?(snapshot)
    }

    // MARK: - Active Connectivity Probing

    func probe(config: UnblockSourceConfig) async -> AudioSourceHealthRecord {
        markChecking(sourceId: config.id)
        let start = ContinuousClock.now

        switch config.kind {
        case .jsScript(_, let script):
            let trimmed = script.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                recordFailure(sourceId: config.id, reason: "脚本为空", isUnreachable: true)
                return record(for: config.id)
            }
            let elapsedMs = Self.elapsedMilliseconds(since: start)
            recordSuccess(sourceId: config.id, latencyMs: elapsedMs)
            return record(for: config.id)

        case .builtInGD, .builtInOIAPI, .serverMatch, .serverNcmget, .customHTTP:
            guard let probeURL = config.probeURL else {
                recordFailure(sourceId: config.id, reason: "无效地址", isUnreachable: true)
                return record(for: config.id)
            }
            let timeout = config.probeTimeoutSeconds
            var request = URLRequest(url: probeURL)
            request.httpMethod = "HEAD"
            request.timeoutInterval = timeout
            let session = AudioSourceManager.sharedEphemeralSession

            do {
                let (_, response) = try await session.data(for: request)
                let elapsedMs = Self.elapsedMilliseconds(since: start)
                if let http = response as? HTTPURLResponse {
                    // 任何 1xx-4xx HTTP 响应都说明服务进程存活可达（例如本地根路径返回 404/400）
                    if http.statusCode < 500 {
                        recordSuccess(sourceId: config.id, latencyMs: elapsedMs)
                    } else {
                        recordFailure(
                            sourceId: config.id,
                            reason: "HTTP \(http.statusCode)",
                            isUnreachable: false
                        )
                    }
                } else {
                    recordSuccess(sourceId: config.id, latencyMs: elapsedMs)
                }
            } catch let urlError as URLError where urlError.code == .timedOut {
                recordFailure(sourceId: config.id, reason: "连接超时", isUnreachable: true)
            } catch let urlError as URLError where urlError.code == .cannotConnectToHost || urlError.code == .cannotFindHost {
                recordFailure(sourceId: config.id, reason: "无法连接", isUnreachable: true)
            } catch {
                recordFailure(sourceId: config.id, reason: error.localizedDescription, isUnreachable: true)
            }
            return record(for: config.id)
        }
    }

    func probeAll(_ configs: [UnblockSourceConfig]) async {
        await withTaskGroup(of: Void.self) { group in
            for config in configs {
                group.addTask { [self] in
                    _ = await self.probe(config: config)
                }
            }
        }
    }

    static func elapsedMilliseconds(since start: ContinuousClock.Instant) -> Int {
        let elapsed = ContinuousClock.now - start
        let ms = Double(elapsed.components.seconds) * 1000.0
            + Double(elapsed.components.attoseconds) / 1_000_000_000_000_000.0
        return max(1, Int(ms.rounded()))
    }
}

// MARK: - MainActor SwiftUI Observer

@MainActor
@Observable
final class AudioSourceHealthObserver {
    static let shared = AudioSourceHealthObserver()

    var records: [UUID: AudioSourceHealthRecord] = [:]
    var isProbingAll: Bool = false

    private init() {
        self.records = AudioSourceHealthTracker.shared.snapshot()
        AudioSourceHealthTracker.shared.setChangeHandler { snapshot in
            Task { @MainActor in
                AudioSourceHealthObserver.shared.records = snapshot
            }
        }
    }

    func record(for sourceId: UUID) -> AudioSourceHealthRecord {
        records[sourceId] ?? AudioSourceHealthRecord()
    }

    func probeSingle(_ config: UnblockSourceConfig) async {
        _ = await AudioSourceHealthTracker.shared.probe(config: config)
    }

    func probeAll(_ configs: [UnblockSourceConfig]) async {
        guard !isProbingAll else { return }
        isProbingAll = true
        defer { isProbingAll = false }
        await AudioSourceHealthTracker.shared.probeAll(configs)
    }
}

// MARK: - Resilient Unblock Source Wrapper (Timeout + Circuit Breaker)

/// 包装任意 NCMUnblockSource，在匹配链路中注入熔断跳过、请求超时与健康遥测
nonisolated final class ResilientUnblockSource: NCMUnblockSource, @unchecked Sendable {
    let sourceId: UUID
    let inner: NCMUnblockSource
    let tracker: AudioSourceHealthTracker
    let timeoutSeconds: TimeInterval

    var name: String { inner.name }
    var sourceType: UnblockSourceType { inner.sourceType }

    init(
        sourceId: UUID,
        inner: NCMUnblockSource,
        tracker: AudioSourceHealthTracker = .shared,
        timeoutSeconds: TimeInterval = 3.0
    ) {
        self.sourceId = sourceId
        self.inner = inner
        self.tracker = tracker
        self.timeoutSeconds = max(0.2, timeoutSeconds)
    }

    func match(id: Int, title: String?, artist: String?, quality: String) async throws -> UnblockResult {
        let now = Date()
        let currentRecord = tracker.record(for: sourceId)
        if currentRecord.isInCooldown(now: now) {
            let remaining = currentRecord.remainingCooldownSeconds(now: now)
            throw AudioSourceHealthError.circuitOpen(sourceName: name, remainingSeconds: remaining)
        }

        let start = ContinuousClock.now
        do {
            let result = try await runWithTimeout(seconds: timeoutSeconds) {
                try await self.inner.match(id: id, title: title, artist: artist, quality: quality)
            }
            let latencyMs = AudioSourceHealthTracker.elapsedMilliseconds(since: start)
            if !result.url.isEmpty {
                tracker.recordSuccess(sourceId: sourceId, latencyMs: latencyMs)
            } else {
                // 空结果说明服务可达但未命中该曲目，不触发硬熔断
                tracker.recordFailure(sourceId: sourceId, reason: "未匹配到链接", isUnreachable: false)
            }
            return result
        } catch {
            tracker.recordFailure(sourceId: sourceId, reason: error.localizedDescription, isUnreachable: true)
            throw error
        }
    }

    private func runWithTimeout<T: Sendable>(
        seconds: TimeInterval,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        let sourceName = name
        let state = OSAllocatedUnfairLock<(
            continuation: CheckedContinuation<T, Error>?,
            operationTask: Task<Void, Never>?,
            timeoutTask: Task<Void, Never>?
        )>(initialState: (nil, nil, nil))

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let shouldCancelImmediately = state.withLock { st -> Bool in
                    st.continuation = continuation
                    return false
                }
                if shouldCancelImmediately { return }

                let opTask = Task.detached(priority: .userInitiated) {
                    do {
                        let value = try await operation()
                        let (cont, timer) = state.withLock { st -> (CheckedContinuation<T, Error>?, Task<Void, Never>?) in
                            let c = st.continuation
                            st.continuation = nil
                            let t = st.timeoutTask
                            st.timeoutTask = nil
                            st.operationTask = nil
                            return (c, t)
                        }
                        timer?.cancel()
                        cont?.resume(returning: value)
                    } catch {
                        let (cont, timer) = state.withLock { st -> (CheckedContinuation<T, Error>?, Task<Void, Never>?) in
                            let c = st.continuation
                            st.continuation = nil
                            let t = st.timeoutTask
                            st.timeoutTask = nil
                            st.operationTask = nil
                            return (c, t)
                        }
                        timer?.cancel()
                        cont?.resume(throwing: error)
                    }
                }

                let timerTask = Task.detached(priority: .userInitiated) {
                    do {
                        try await Task.sleep(for: .seconds(seconds))
                    } catch {
                        return
                    }
                    let (cont, op) = state.withLock { st -> (CheckedContinuation<T, Error>?, Task<Void, Never>?) in
                        let c = st.continuation
                        st.continuation = nil
                        let o = st.operationTask
                        st.operationTask = nil
                        st.timeoutTask = nil
                        return (c, o)
                    }
                    op?.cancel()
                    cont?.resume(throwing: AudioSourceHealthError.timedOut(sourceName: sourceName, seconds: seconds))
                }

                let tasksToCancel = state.withLock { st -> (Task<Void, Never>?, Task<Void, Never>?) in
                    guard st.continuation != nil else {
                        return (opTask, timerTask)
                    }
                    st.operationTask = opTask
                    st.timeoutTask = timerTask
                    return (nil, nil)
                }
                tasksToCancel.0?.cancel()
                tasksToCancel.1?.cancel()
            }
        } onCancel: {
            let (cont, op, timer) = state.withLock { st -> (CheckedContinuation<T, Error>?, Task<Void, Never>?, Task<Void, Never>?) in
                let c = st.continuation
                st.continuation = nil
                let o = st.operationTask
                let t = st.timeoutTask
                st.operationTask = nil
                st.timeoutTask = nil
                return (c, o, t)
            }
            op?.cancel()
            timer?.cancel()
            cont?.resume(throwing: CancellationError())
        }
    }
}
