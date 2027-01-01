//
//  AudioSourceManager+Subscription.swift
//  glMusic
//
//  Created by go love on 12/28/26.
//

import Foundation
import os
@preconcurrency import NeteaseCloudMusicAPI

// MARK: - Subscription & Remote Manifest Models

nonisolated struct AudioSourceSubscription: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var url: String
    var lastUpdatedAt: Date?
    var lastError: String?
    var sourceCount: Int

    init(
        id: UUID = UUID(),
        name: String,
        url: String,
        lastUpdatedAt: Date? = nil,
        lastError: String? = nil,
        sourceCount: Int = 0
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.lastUpdatedAt = lastUpdatedAt
        self.lastError = lastError
        self.sourceCount = sourceCount
    }
}

nonisolated struct RemoteManifestEntry: Codable, Equatable, Sendable {
    let name: String
    let type: String
    let url: String
    let template: String?
    let enabled: Bool?
}

nonisolated struct RemoteSourceManifest: Codable, Equatable, Sendable {
    let name: String?
    let version: String?
    let sources: [RemoteManifestEntry]
}

// MARK: - Subscription Parsing, Merging & Network Refresh

extension AudioSourceManager {

    nonisolated static let maxRemoteScriptBytes = 2 * 1024 * 1024 // 2 MB

    nonisolated static func isHTTPS(_ urlString: String) -> Bool {
        URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines))?
            .scheme?.lowercased() == "https"
    }

    nonisolated static func isLoopback(_ urlString: String) -> Bool {
        guard let host = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines))?
            .host?.lowercased() else {
            return false
        }
        return host == "127.0.0.1" || host == "localhost" || host == "::1"
    }

    /// 解析远程订阅 JSON（兼容 `{ "name": ..., "sources": [...] }` 与纯数组 `[...]` 两种格式）
    nonisolated static func parseManifest(
        from data: Data,
        fallbackName: String
    ) throws -> (name: String, entries: [RemoteManifestEntry]) {
        let decoder = JSONDecoder()
        if let manifest = try? decoder.decode(RemoteSourceManifest.self, from: data) {
            let resolvedName = manifest.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (
                name: (resolvedName?.isEmpty == false) ? resolvedName! : fallbackName,
                entries: manifest.sources
            )
        }
        if let array = try? decoder.decode([RemoteManifestEntry].self, from: data) {
            return (name: fallbackName, entries: array)
        }
        throw AudioSourceError.invalidManifest
    }

    /// 将订阅条目转换为 UnblockSourceConfig（支持 serverMatch / serverNcmget / customHTTP / jsScript，JS 下载并发执行且保留原序）
    nonisolated static func materializeManifestEntries(
        _ entries: [RemoteManifestEntry],
        subscriptionId: UUID,
        fetchScript: @Sendable @escaping (URL) async throws -> String = { try await AudioSourceManager.downloadScript(from: $0) }
    ) async -> [UnblockSourceConfig] {
        // 先并发拉取所有远程 JS 脚本（上限 4 路），再按原始条目顺序组装配置
        let jsTargets: [(index: Int, url: URL)] = entries.enumerated().compactMap { index, entry in
            let kindKey = entry.type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard kindKey == "jsscript" || kindKey == "js",
                  let normalizedURL = try? normalizedHTTPURL(entry.url),
                  let scriptURL = URL(string: normalizedURL) else { return nil }
            return (index, scriptURL)
        }
        var downloadedScripts: [Int: String] = [:]
        if !jsTargets.isEmpty {
            await withTaskGroup(of: (Int, String)?.self) { group in
                var iterator = jsTargets.makeIterator()
                for _ in 0..<min(4, jsTargets.count) {
                    if let target = iterator.next() {
                        group.addTask {
                            guard let script = try? await fetchScript(target.url) else { return nil }
                            return (target.index, script)
                        }
                    }
                }
                while let result = await group.next() {
                    if let (idx, script) = result { downloadedScripts[idx] = script }
                    if let nextTarget = iterator.next() {
                        group.addTask {
                            guard let script = try? await fetchScript(nextTarget.url) else { return nil }
                            return (nextTarget.index, script)
                        }
                    }
                }
            }
        }

        var configs: [UnblockSourceConfig] = []
        configs.reserveCapacity(entries.count)

        for (index, entry) in entries.enumerated() {
            let trimmedName = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let normalizedURL = try? normalizedHTTPURL(entry.url) else { continue }
            let enabled = entry.enabled ?? true
            let kindKey = entry.type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

            switch kindKey {
            case "servermatch", "match":
                configs.append(UnblockSourceConfig(
                    id: UUID(),
                    isEnabled: enabled,
                    kind: .serverMatch(name: trimmedName.isEmpty ? "订阅后端 (match)" : trimmedName, serverUrl: normalizedURL),
                    subscriptionId: subscriptionId
                ))
            case "serverncmget", "ncmget":
                configs.append(UnblockSourceConfig(
                    id: UUID(),
                    isEnabled: enabled,
                    kind: .serverNcmget(name: trimmedName.isEmpty ? "订阅后端 (ncmget)" : trimmedName, serverUrl: normalizedURL),
                    subscriptionId: subscriptionId
                ))
            case "customhttp", "http":
                let cleanTemplate = entry.template?.trimmingCharacters(in: .whitespacesAndNewlines)
                configs.append(UnblockSourceConfig(
                    id: UUID(),
                    isEnabled: enabled,
                    kind: .customHTTP(
                        name: trimmedName.isEmpty ? "订阅 HTTP" : trimmedName,
                        baseURL: normalizedURL,
                        urlTemplate: (cleanTemplate?.isEmpty == false) ? cleanTemplate : nil
                    ),
                    subscriptionId: subscriptionId
                ))
            case "jsscript", "js":
                guard let script = downloadedScripts[index] else { continue }
                let resolvedName = trimmedName.isEmpty
                    ? JSScriptSource(name: "订阅 JS 音源", script: script).name
                    : trimmedName
                configs.append(UnblockSourceConfig(
                    id: UUID(),
                    isEnabled: enabled,
                    kind: .jsScript(name: resolvedName, script: script),
                    subscriptionId: subscriptionId
                ))
            default:
                continue
            }
        }
        return configs
    }

    /// 合并订阅更新：完整保留用户手动添加的音源与内置源，仅替换同一 subscriptionId 的条目，并尽量沿用用户原有的启停状态
    nonisolated static func mergedConfigs(
        existing: [UnblockSourceConfig],
        incoming: [UnblockSourceConfig],
        subscriptionId: UUID
    ) -> [UnblockSourceConfig] {
        var previousEnabledByKey: [String: Bool] = [:]
        for item in existing where item.subscriptionId == subscriptionId {
            previousEnabledByKey[item.subscriptionDedupeKey] = item.isEnabled
        }

        let kept = existing.filter { $0.subscriptionId != subscriptionId }
        let updatedIncoming = incoming.map { item -> UnblockSourceConfig in
            var copy = item
            if let prevEnabled = previousEnabledByKey[item.subscriptionDedupeKey] {
                copy.isEnabled = prevEnabled
            }
            return copy
        }

        // 将订阅源追加到用户自建/本地源之后、GD 内置兜底源之前
        if let gdIndex = kept.firstIndex(where: { $0.id == UnblockSourceConfig.builtInGDId }) {
            var result = kept
            result.insert(contentsOf: updatedIncoming, at: gdIndex)
            return result
        }
        return kept + updatedIncoming
    }

    nonisolated static func downloadManifestData(from url: URL) async throws -> Data {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode ?? 200 == 200,
              !data.isEmpty,
              data.count <= maxRemoteScriptBytes else {
            throw AudioSourceError.manifestDownloadFailed
        }
        return data
    }

    // MARK: - Subscription Mutations

    @discardableResult
    func addSubscription(name: String, urlString: String) async throws -> AudioSourceSubscription {
        let validURL = try Self.normalizedHTTPURL(urlString)
        guard let url = URL(string: validURL) else { throw AudioSourceError.invalidURL }

        let data = try await Self.downloadManifestData(from: url)
        let fallbackName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (url.host ?? "远程订阅")
            : name.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = try Self.parseManifest(from: data, fallbackName: fallbackName)

        let subscriptionId = UUID()
        let materialized = await Self.materializeManifestEntries(parsed.entries, subscriptionId: subscriptionId)
        guard !materialized.isEmpty else {
            throw AudioSourceError.invalidManifest
        }

        let resolvedName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? parsed.name
            : name.trimmingCharacters(in: .whitespacesAndNewlines)

        let sub = AudioSourceSubscription(
            id: subscriptionId,
            name: resolvedName,
            url: validURL,
            lastUpdatedAt: Date(),
            lastError: nil,
            sourceCount: materialized.count
        )

        subscriptions.append(sub)
        sources = Self.mergedConfigs(existing: sources, incoming: materialized, subscriptionId: subscriptionId)
        return sub
    }

    @discardableResult
    func refreshSubscription(id: UUID) async throws -> Int {
        guard let idx = subscriptions.firstIndex(where: { $0.id == id }),
              let url = URL(string: subscriptions[idx].url) else {
            throw AudioSourceError.invalidURL
        }

        do {
            let data = try await Self.downloadManifestData(from: url)
            let parsed = try Self.parseManifest(from: data, fallbackName: subscriptions[idx].name)
            let materialized = await Self.materializeManifestEntries(parsed.entries, subscriptionId: id)
            guard !materialized.isEmpty else {
                throw AudioSourceError.invalidManifest
            }

            sources = Self.mergedConfigs(existing: sources, incoming: materialized, subscriptionId: id)
            subscriptions[idx].lastUpdatedAt = Date()
            subscriptions[idx].lastError = nil
            subscriptions[idx].sourceCount = materialized.count
            return materialized.count
        } catch {
            subscriptions[idx].lastError = error.localizedDescription
            throw error
        }
    }

    func refreshAllSubscriptions() async -> (succeeded: Int, failed: Int) {
        let ids = subscriptions.map(\.id)
        guard !ids.isEmpty else { return (0, 0) }
        var succeeded = 0
        var failed = 0
        await withTaskGroup(of: Bool.self) { group in
            var iterator = ids.makeIterator()
            for _ in 0..<min(4, ids.count) {
                if let id = iterator.next() {
                    group.addTask { @MainActor in
                        do {
                            _ = try await self.refreshSubscription(id: id)
                            return true
                        } catch {
                            return false
                        }
                    }
                }
            }
            while let ok = await group.next() {
                if ok { succeeded += 1 } else { failed += 1 }
                if let nextId = iterator.next() {
                    group.addTask { @MainActor in
                        do {
                            _ = try await self.refreshSubscription(id: nextId)
                            return true
                        } catch {
                            return false
                        }
                    }
                }
            }
        }
        return (succeeded, failed)
    }

    func removeSubscription(id: UUID) {
        subscriptions.removeAll { $0.id == id }
        sources.removeAll { $0.subscriptionId == id }
    }
}
