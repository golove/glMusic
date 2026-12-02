import Foundation

// MARK: - Playlist

struct APIAvatarDetail: Codable, Hashable {
    let userType: Int?
    let identityLevel: Int?
    let identityIconUrl: String?
}

struct APIPlaylistCreator: Codable, Hashable {
    let userId: Int?
    let userType: Int?
    let nickname: String?
    let avatarUrl: String?
    let authStatus: Int?
    let avatarDetail: APIAvatarDetail?

    var displayAvatar: String? {
        avatarUrl?.httpsURL
    }

    var isOfficial: Bool {
        if userId == 1 || userId == 1463586082 { return true }
        if userType == 2 || userType == 10 { return true }
        if let nick = nickname {
            if nick.contains("云音乐") || nick.contains("网易") || nick.contains("官方") || nick.contains("云村") {
                return true
            }
        }
        if let icon = avatarDetail?.identityIconUrl, icon.contains("4788940880") {
            return true
        }
        return false
    }
}

struct APIPlaylist: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let coverImgUrl: String?
    let picUrl: String?
    let playCount: Int?
    let trackCount: Int?
    let userId: Int?
    let description: String?
    let creator: APIPlaylistCreator?
    let tags: [String]?

    var displayCover: String? {
        (coverImgUrl ?? picUrl)?.httpsURL
    }

    var isOfficial: Bool {
        if userId == 1 || userId == 1463586082 { return true }
        if let playlistCreator = creator {
            return playlistCreator.isOfficial
        }
        return false
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: APIPlaylist, rhs: APIPlaylist) -> Bool { lhs.id == rhs.id }
}

struct TopPlaylistResponse: Codable {
    let playlists: [APIPlaylist]?
    let total: Int?
    let more: Bool?
    let cat: String?
    let code: Int?
}

struct APIPlaylistTag: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let category: Int?
    let hot: Bool?
    let position: Int?
}

struct PlaylistHotTagsResponse: Codable {
    let tags: [APIPlaylistTag]?
    let code: Int?
}

struct PersonalizedResponse: Codable {
    let result: [APIPlaylist]?
    let code: Int?
}

struct PlaylistTracksResponse: Codable {
    let songs: [APISong]?
    let code: Int?
}

struct PlaylistDetailFullResponse: Codable {
    let playlist: APIPlaylist?
    let code: Int?
}

// MARK: - Personalized New Song

struct PersonalizedNewSongResponse: Codable {
    let result: [NewSongWrapper]?
    let code: Int?
}

struct NewSongWrapper: Codable, Identifiable {
    let id: Int
    let name: String?
    let song: APISong?
    let picUrl: String?

    var asAPISong: APISong? {
        guard let songItem = song else { return nil }
        if songItem.coverUrl == nil || songItem.coverUrl?.isEmpty == true, let pic = picUrl {
            let safePic = pic.hasPrefix("http://") ? pic.replacingOccurrences(of: "http://", with: "https://") : pic
            return APISong(
                id: songItem.id,
                name: songItem.name,
                artists: songItem.artists,
                album: APIAlbumBrief(id: songItem.album?.id, name: songItem.album?.name, picUrl: safePic),
                duration: songItem.duration
            )
        }
        return songItem
    }
}

// MARK: - Banner

struct BannerResponse: Codable {
    let banners: [APIBanner]?
    let code: Int?
}

struct APIBanner: Codable, Identifiable {
    let imageUrl: String
    let bigImageUrl: String?
    let targetId: Int?
    let targetType: Int?
    let typeTitle: String?
    let url: String?
    var id: String { "\(targetType ?? 0)_\(targetId ?? 0)_\(imageUrl)" }
}

// MARK: - Artist

struct TopArtistsResponse: Codable {
    let artists: [APIArtistDetail]?
    let code: Int?
}

struct APIArtistDetail: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let picUrl: String?
    let img1v1Url: String?
    let albumSize: Int?
    let musicSize: Int?
    var cover: String?
    var avatar: String?

    var avatarUrl: String? {
        SafeURLHelper.chooseImage(from: [img1v1Url, picUrl, avatar, cover])
    }

    var coverUrl: String? {
        SafeURLHelper.chooseImage(from: [picUrl, cover, img1v1Url, avatar])
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: APIArtistDetail, rhs: APIArtistDetail) -> Bool { lhs.id == rhs.id }
}

// MARK: - Album

struct APIAlbumDetail: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let picUrl: String?
    let artist: APIArtistBrief?
    let size: Int?
    let description: String?
    let publishTime: Int?
    let company: String?

    var coverUrl: String? {
        picUrl?.httpsURL
    }

    private static let yearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy"
        return formatter
    }()

    private static let publishDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy年M月d日"
        return formatter
    }()

    var publishYear: String {
        guard let time = publishTime, time > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(time) / 1000.0)
        return Self.yearFormatter.string(from: date)
    }

    var publishDateText: String {
        guard let time = publishTime, time > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(time) / 1000.0)
        return Self.publishDateFormatter.string(from: date)
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: APIAlbumDetail, rhs: APIAlbumDetail) -> Bool { lhs.id == rhs.id }
}

struct NewAlbumsResponse: Codable {
    let albums: [APIAlbumDetail]?
    let code: Int?
}

struct AlbumDetailResponse: Codable {
    let album: APIAlbumDetail?
    let songs: [APISong]?
    let code: Int?
}

// MARK: - Artist Detail & Albums

struct ArtistDetailResponse: Codable {
    let artist: APIArtistDetail?
    let hotSongs: [APISong]?
    let code: Int?
}

struct ArtistAlbumResponse: Codable {
    let hotAlbums: [APIAlbumDetail]?
    let code: Int?
}

// MARK: - Daily Recommend Songs

struct DailySongsResponse: Codable {
    let data: DailySongsData?
    let code: Int?
}

struct DailySongsData: Codable {
    let dailySongs: [APISong]?
}

// MARK: - Like

struct LikeListResponse: Codable {
    let ids: [Int]?
    let code: Int?
}

struct BaseAPIResponse: Codable {
    let code: Int?
    let message: String?
}
