import Foundation

// MARK: - Personal FM (私人 FM)

struct PersonalFmResponse: Codable {
    let code: Int?
    let data: [APISong]?
    let popAdjust: Bool?
}

// MARK: - Similar Songs & Intelligence Roaming (相似歌曲与心动模式)

struct SimiSongResponse: Codable {
    let code: Int?
    let songs: [APISong]?
}

struct IntelligenceSongWrapper: Codable {
    let id: Int?
    let recommended: Bool?
    let songInfo: APISong?
    let song: APISong?

    var resolvedSong: APISong? {
        songInfo ?? song
    }
}

struct IntelligenceListResponse: Codable {
    let code: Int?
    let message: String?
    let data: [IntelligenceSongWrapper]?
}

// MARK: - Hot Search

struct HotSearchResponse: Codable {
    let data: [HotSearchItem]?
    let code: Int?
}

struct HotSearchItem: Codable, Identifiable {
    let searchWord: String
    let score: Int?
    let content: String?
    var id: String { searchWord }
}

// MARK: - Toplist

struct ToplistResponse: Codable {
    let list: [APIPlaylist]?
    let code: Int?
}

// MARK: - User Playlist

struct UserPlaylistResponse: Codable {
    let playlist: [APIPlaylist]?
    let code: Int?
}


// MARK: - QR Login

struct QRKeyResponse: Codable {
    let data: QRKeyData?
    let code: Int?
}

struct QRKeyData: Codable {
    let unikey: String?
}

struct QRCreateResponse: Codable {
    let data: QRCreateData?
    let code: Int?
}

struct QRCreateData: Codable {
    let qrurl: String?
    let qrimg: String?
}

struct QRCheckResponse: Codable {
    let code: Int?
    let message: String?
    let cookie: String?
}

// MARK: - Login Status

struct LoginStatusResponse: Codable {
    let data: LoginStatusData?
}

struct LoginStatusData: Codable {
    let profile: UserProfile?
}

struct UserProfile: Codable {
    let userId: Int?
    let nickname: String?
    let avatarUrl: String?

    var displayAvatar: String? {
        avatarUrl?.httpsURL
    }
}
