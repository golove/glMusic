//
//  NetworkCache.swift
//  glMusic
//
//  Created by go love on 10/23/26.
//

import Foundation
import CryptoKit

// MARK: - API Cache Layer (L1 内存 + L2 磁盘二级缓存体系，支持 SHA-256 防冲突与容量限制)

actor APICache {
    static let shared = APICache()

    private final class CacheEntryBox {
        let data: Any
        let expiration: Date
        init(data: Any, expiration: Date) {
            self.data = data
            self.expiration = expiration
        }
    }

    private struct DiskEntry: Codable {
        let rawData: Data
        let expiration: Date
    }

    /// L1 内存缓存：使用带容量限制与系统内存压力自动释放机制的 NSCache
    private let memoryCache: NSCache<NSString, CacheEntryBox> = {
        let cache = NSCache<NSString, CacheEntryBox>()
        cache.countLimit = 500 // 限制最大缓存条目数，防止无上限膨胀
        return cache
    }()

    private let diskCacheDirectory: URL
    private let maxDiskBytes: Int64 = 150 * 1024 * 1024 // 150 MB 磁盘配额
    private var lastTrimTime: Date = .distantPast

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let dir = caches.appendingPathComponent("APICache", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        self.diskCacheDirectory = dir
    }

    /// 使用 SHA-256 哈希作为文件名，彻底杜绝特殊字符替换造成的缓存键碰撞冲突
    private func fileURL(for key: String) -> URL {
        let hash = SHA256.hash(data: Data(key.utf8))
        let hex = hash.map { String(format: "%02x", $0) }.joined()
        return diskCacheDirectory.appendingPathComponent("\(hex).cache")
    }

    func get<T>(_ key: String) -> T? {
        let nsKey = key as NSString

        // 1. 优先从 L1 内存缓存命中
        if let entry = memoryCache.object(forKey: nsKey) {
            if Date() < entry.expiration {
                return entry.data as? T
            } else {
                memoryCache.removeObject(forKey: nsKey)
                removeDiskCache(for: key)
                return nil
            }
        }

        // 2. 从 L2 磁盘缓存查询并回填
        if let decodableType = T.self as? any Decodable.Type {
            let targetURL = fileURL(for: key)
            if FileManager.default.fileExists(atPath: targetURL.path),
               let fileData = try? Data(contentsOf: targetURL),
               let diskEntry = try? JSONDecoder().decode(DiskEntry.self, from: fileData) {
                if Date() < diskEntry.expiration {
                    if let decoded = try? JSONDecoder().decode(decodableType, from: diskEntry.rawData) as? T {
                        memoryCache.setObject(
                            CacheEntryBox(data: decoded, expiration: diskEntry.expiration),
                            forKey: nsKey
                        )
                        // 3. 命中读取时刷新文件修改时间，实现真正按访问时间排序的 LRU
                        try? FileManager.default.setAttributes(
                            [.modificationDate: Date()],
                            ofItemAtPath: targetURL.path
                        )
                        return decoded
                    }
                } else {
                    try? FileManager.default.removeItem(at: targetURL)
                }
            }
        }

        return nil
    }

    func set<T>(_ key: String, value: T, ttl: TimeInterval) {
        let expiration = Date().addingTimeInterval(ttl)
        let nsKey = key as NSString

        // 1. 写入 L1 内存
        memoryCache.setObject(CacheEntryBox(data: value, expiration: expiration), forKey: nsKey)

        // 2. 异步序列化写入 L2 磁盘缓存
        if let encodableVal = value as? any Encodable {
            let targetURL = fileURL(for: key)
            Task.detached(priority: .background) {
                if let rawData = try? JSONEncoder().encode(encodableVal) {
                    let diskEntry = DiskEntry(rawData: rawData, expiration: expiration)
                    if let entryData = try? JSONEncoder().encode(diskEntry) {
                        try? entryData.write(to: targetURL, options: .atomic)
                    }
                }
            }
        }

        trimDiskCacheIfNeeded()
    }

    func remove(_ key: String) {
        memoryCache.removeObject(forKey: key as NSString)
        removeDiskCache(for: key)
    }

    private func removeDiskCache(for key: String) {
        let targetURL = fileURL(for: key)
        try? FileManager.default.removeItem(at: targetURL)
    }

    func clearAll() {
        memoryCache.removeAllObjects()
        if let files = try? FileManager.default.contentsOfDirectory(
            at: diskCacheDirectory,
            includingPropertiesForKeys: nil
        ) {
            for fileURL in files {
                try? FileManager.default.removeItem(at: fileURL)
            }
        }
    }

    /// 定期 LRU 淘汰：超过 150MB 配额时，自动清理最早修改的缓存文件至安全水位
    private func trimDiskCacheIfNeeded() {
        let now = Date()
        guard now.timeIntervalSince(lastTrimTime) > 300 else { return } // 最多每 5 分钟触发一次
        lastTrimTime = now

        let dir = diskCacheDirectory
        let maxBytes = maxDiskBytes

        Task.detached(priority: .utility) {
            guard let files = try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
            ) else { return }

            var totalSize: Int64 = 0
            var fileItems: [(url: URL, size: Int64, date: Date)] = []

            for file in files {
                guard file.pathExtension == "cache",
                      let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else {
                    continue
                }
                let size = Int64(values.fileSize ?? 0)
                let date = values.contentModificationDate ?? Date.distantPast
                totalSize += size
                fileItems.append((file, size, date))
            }

            if totalSize > maxBytes {
                let sorted = fileItems.sorted(by: { $0.date < $1.date })
                var currentSize = totalSize
                let targetSize = Int64(Double(maxBytes) * 0.75)

                for item in sorted {
                    if currentSize <= targetSize { break }
                    try? FileManager.default.removeItem(at: item.url)
                    currentSize -= item.size
                }
            }
        }
    }
}
