import Foundation
import AVFoundation

// MARK: - DownloadManager Audio Metadata Extraction Extension

struct LocalAudioMetadata {
    var title: String
    var artist: String
    var album: String
    var durationMs: Int
    var artworkData: Data?
    var lyricText: String?
}

extension DownloadManager {
    private struct CommonInfo {
        var title: String?
        var artist: String?
        var album: String?
        var artwork: Data?
    }

    private struct FormatInfo {
        var title: String?
        var artist: String?
        var album: String?
        var artwork: Data?
        var lyric: String?
    }

    /// 提取音频文件的元数据、时长、封面与伴生歌词
    func extractMetadata(from fileURL: URL) async -> LocalAudioMetadata {
        let asset = AVURLAsset(url: fileURL)
        let filename = fileURL.deletingPathExtension().lastPathComponent

        let durationMs = await extractDuration(from: asset)
        let common = await extractCommonMetadata(from: asset)
        let format = await extractFormatMetadata(
            from: asset,
            existingTitle: common.title,
            existingArtist: common.artist,
            existingAlbum: common.album,
            existingArtwork: common.artwork
        )

        let title = format.title ?? common.title
        let artist = format.artist ?? common.artist
        let album = format.album ?? common.album
        let artworkData = format.artwork ?? common.artwork
        let lyricText = format.lyric ?? loadCompanionLyrics(for: fileURL)

        let resolved = resolveSongInfo(filename: filename, title: title, artist: artist, album: album)

        return LocalAudioMetadata(
            title: resolved.title,
            artist: resolved.artist,
            album: resolved.album,
            durationMs: durationMs,
            artworkData: artworkData,
            lyricText: lyricText
        )
    }

    private func extractDuration(from asset: AVURLAsset) async -> Int {
        guard let duration = try? await asset.load(.duration) else { return 0 }
        let seconds = CMTimeGetSeconds(duration)
        return (seconds.isFinite && seconds > 0) ? Int(seconds * 1000) : 0
    }

    private func extractCommonMetadata(from asset: AVURLAsset) async -> CommonInfo {
        guard let common = try? await asset.load(.commonMetadata) else {
            return CommonInfo()
        }
        var info = CommonInfo()

        for item in common {
            guard let key = item.commonKey?.rawValue else { continue }
            switch key {
            case "title":
                if let val = try? await item.load(.stringValue), !val.trimmingCharacters(in: .whitespaces).isEmpty {
                    info.title = val.trimmingCharacters(in: .whitespaces)
                }
            case "artist":
                if let val = try? await item.load(.stringValue), !val.trimmingCharacters(in: .whitespaces).isEmpty {
                    info.artist = val.trimmingCharacters(in: .whitespaces)
                }
            case "albumName":
                if let val = try? await item.load(.stringValue), !val.trimmingCharacters(in: .whitespaces).isEmpty {
                    info.album = val.trimmingCharacters(in: .whitespaces)
                }
            case "artwork":
                if let data = try? await item.load(.dataValue) {
                    info.artwork = data
                }
            default:
                break
            }
        }
        return info
    }

    private func extractFormatMetadata(
        from asset: AVURLAsset,
        existingTitle: String?,
        existingArtist: String?,
        existingAlbum: String?,
        existingArtwork: Data?
    ) async -> FormatInfo {
        var info = FormatInfo(
            title: existingTitle,
            artist: existingArtist,
            album: existingAlbum,
            artwork: existingArtwork
        )
        guard let formats = try? await asset.load(.availableMetadataFormats) else {
            return info
        }

        for format in formats {
            guard let items = try? await asset.loadMetadata(for: format) else { continue }
            for item in items {
                if info.title == nil && (item.identifier == .id3MetadataTitleDescription ||
                                         item.identifier == .iTunesMetadataSongName) {
                    if let val = try? await item.load(.stringValue), !val.isEmpty {
                        info.title = val.trimmingCharacters(in: .whitespaces)
                    }
                }
                if info.artist == nil && (item.identifier == .id3MetadataLeadPerformer ||
                                          item.identifier == .iTunesMetadataArtist) {
                    if let val = try? await item.load(.stringValue), !val.isEmpty {
                        info.artist = val.trimmingCharacters(in: .whitespaces)
                    }
                }
                if info.album == nil && (item.identifier == .id3MetadataAlbumTitle ||
                                         item.identifier == .iTunesMetadataAlbum) {
                    if let val = try? await item.load(.stringValue), !val.isEmpty {
                        info.album = val.trimmingCharacters(in: .whitespaces)
                    }
                }
                if info.artwork == nil && (item.identifier == .id3MetadataAttachedPicture ||
                                           item.identifier == .iTunesMetadataCoverArt) {
                    info.artwork = try? await item.load(.dataValue)
                }
                if info.lyric == nil && (item.identifier == .id3MetadataUnsynchronizedLyric ||
                                         item.commonKey?.rawValue == "lyrics") {
                    info.lyric = try? await item.load(.stringValue)
                }
            }
        }
        return info
    }

    private func loadCompanionLyrics(for fileURL: URL) -> String? {
        let lrcCandidates = [
            fileURL.deletingPathExtension().appendingPathExtension("lrc"),
            fileURL.deletingPathExtension().appendingPathExtension("LRC")
        ]
        for candidate in lrcCandidates {
            guard FileManager.default.fileExists(atPath: candidate.path) else { continue }
            if let text = try? String(contentsOf: candidate, encoding: .utf8), !text.isEmpty {
                return text
            }
            if let text = try? String(contentsOf: candidate, encoding: .unicode), !text.isEmpty {
                return text
            }
            let gbkEncoding = String.Encoding(
                rawValue: CFStringConvertEncodingToNSStringEncoding(
                    CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
                )
            )
            if let text = try? String(contentsOf: candidate, encoding: gbkEncoding), !text.isEmpty {
                return text
            }
        }
        return nil
    }

    private func resolveSongInfo(
        filename: String,
        title: String?,
        artist: String?,
        album: String?
    ) -> (title: String, artist: String, album: String) {
        var finalTitle = title ?? ""
        var finalArtist = artist ?? ""
        let finalAlbum = (album?.isEmpty ?? true) ? "本地音乐" : album!

        if finalTitle.isEmpty {
            if filename.contains(" - ") {
                let parts = filename.components(separatedBy: " - ")
                if parts.count >= 2 {
                    if finalArtist.isEmpty {
                        finalArtist = parts[0].trimmingCharacters(in: .whitespaces)
                    }
                    finalTitle = parts[1...].joined(separator: " - ").trimmingCharacters(in: .whitespaces)
                } else {
                    finalTitle = filename
                }
            } else {
                finalTitle = filename
            }
        }

        if let match = try? /^\d{1,3}[\.\-\s]+(.+)/.wholeMatch(in: finalTitle) {
            finalTitle = String(match.1).trimmingCharacters(in: .whitespaces)
        }

        if finalArtist.isEmpty {
            finalArtist = "未知艺人"
        }

        return (finalTitle, finalArtist, finalAlbum)
    }
}
