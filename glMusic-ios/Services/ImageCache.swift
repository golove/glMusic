//
//  ImageCache.swift
//  glMusic-ios
//
//  Created by go love on 12/12/26.
//

import ImageIO
import UIKit

/// Lightweight in-memory + disk-backed image loader that decodes off the main thread
/// to eliminate AsyncImage scroll flicker and main-thread UIImage(data:) decoding.
@MainActor
final class ImageCache {
    static let shared = ImageCache()

    private let memoryCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 300
        cache.totalCostLimit = 64 * 1024 * 1024 // 64 MB
        return cache
    }()

    private let session: URLSession = {
        let urlCache = URLCache(
            memoryCapacity: 32 * 1024 * 1024,
            diskCapacity: 200 * 1024 * 1024
        )
        let config = URLSessionConfiguration.default
        config.urlCache = urlCache
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    private var inFlightTasks: [String: Task<UIImage?, Never>] = [:]

    private init() {}

    func cachedImage(for url: URL) -> UIImage? {
        memoryCache.object(forKey: url.absoluteString as NSString)
    }

    func cachedLocalImage(key: String) -> UIImage? {
        memoryCache.object(forKey: key as NSString)
    }

    func loadImage(from url: URL) async -> UIImage? {
        let key = url.absoluteString
        if let hit = memoryCache.object(forKey: key as NSString) {
            return hit
        }

        if let existingTask = inFlightTasks[key] {
            return await existingTask.value
        }

        let session = self.session
        let task = Task<UIImage?, Never> {
            let decoded = await Self.fetchAndDecode(url: url, session: session)
            return decoded
        }
        inFlightTasks[key] = task
        let image = await task.value
        inFlightTasks[key] = nil

        if let image {
            let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
            memoryCache.setObject(image, forKey: key as NSString, cost: max(1, cost))
        }
        return image
    }

    func decodeLocalImage(data: Data, cacheKey: String) async -> UIImage? {
        if let hit = memoryCache.object(forKey: cacheKey as NSString) {
            return hit
        }
        let image = await Self.decodeOnBackground(data: data, maxPixelSize: 800)
        if let image {
            let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
            memoryCache.setObject(image, forKey: cacheKey as NSString, cost: max(1, cost))
        }
        return image
    }

    nonisolated private static func fetchAndDecode(url: URL, session: URLSession) async -> UIImage? {
        do {
            let (data, response) = try await session.data(from: url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                return nil
            }
            return await decodeOnBackground(data: data, maxPixelSize: 1000)
        } catch {
            return nil
        }
    }

    nonisolated private static func decodeOnBackground(data: Data, maxPixelSize: Int) async -> UIImage? {
        await Task.detached(priority: .userInitiated) { () -> UIImage? in
            if let image = downsampleImage(data: data, maxPixelSize: maxPixelSize) {
                return await image.byPreparingForDisplay() ?? image
            }
            if let fallback = UIImage(data: data) {
                return await fallback.byPreparingForDisplay() ?? fallback
            }
            return nil
        }.value
    }

    nonisolated static func downsampleImage(data: Data, maxPixelSize: Int) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    nonisolated static func compressedArtworkData(from rawData: Data, maxPixelSize: Int = 600) -> Data? {
        guard let downsampled = downsampleImage(data: rawData, maxPixelSize: maxPixelSize) else {
            return rawData.count <= 512 * 1024 ? rawData : nil
        }
        return downsampled.jpegData(compressionQuality: 0.82) ?? rawData
    }
}
