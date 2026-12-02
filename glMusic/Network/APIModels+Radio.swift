import Foundation

// MARK: - DJ Radio (广播 / 电台 / 播客)

struct APIDJRadio: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let picUrl: String?
    let rcmdtext: String?
    let rcmdText: String?
    let category: String?
    let subCount: Int?
    let programCount: Int?
    let desc: String?
    let djHost: APIDJHost?

    enum CodingKeys: String, CodingKey {
        case id, name, picUrl, rcmdtext, rcmdText, category, subCount, programCount, desc
        case djHost = "dj"
    }

    var displayDesc: String {
        desc ?? rcmdtext ?? rcmdText ?? ""
    }

    var displaySubCount: String {
        guard let count = subCount, count > 0 else { return "" }
        if count >= 10000 {
            return String(format: "%.1f万订阅", Double(count) / 10000.0)
        }
        return "\(count) 订阅"
    }

    var displayCover: String? {
        picUrl?.httpsURL
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: APIDJRadio, rhs: APIDJRadio) -> Bool { lhs.id == rhs.id }
}

struct APIDJHost: Codable, Identifiable, Hashable {
    let userId: Int?
    let nickname: String?
    let avatarUrl: String?
    var id: Int { userId ?? 0 }

    var displayAvatar: String? {
        avatarUrl?.httpsURL
    }
}

struct APIDJBanner: Codable, Identifiable, Hashable {
    let targetId: Int?
    let targetType: Int?
    let pic: String?
    let url: String?
    let typeTitle: String?
    var id: String { "\(targetId ?? 0)_\(pic ?? "")" }

    var displayPic: String? {
        pic?.httpsURL
    }
}

struct APIDJCategory: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let pic56x56Url: String?
}

struct APIDJToplistItem: Codable, Identifiable, Hashable {
    let program: APIDJProgram
    let rank: Int?
    var id: Int { program.id }
}

struct APIDJProgram: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let coverUrl: String?
    let listenerCount: Int?
    let duration: Int?
    let createTime: Int64?
    let mainSong: APIDJMainSong?
    let radio: APIDJRadioBrief?
    let djHost: APIDJHost?

    enum CodingKeys: String, CodingKey {
        case id, name, coverUrl, listenerCount, duration, createTime, mainSong, radio
        case djHost = "dj"
    }

    var displayCover: String? {
        (coverUrl ?? radio?.picUrl)?.httpsURL
    }

    var asAPISong: APISong? {
        guard let song = mainSong else { return nil }
        let hostName = djHost?.nickname ?? radio?.name ?? song.artists?.first?.name ?? "电台主播"
        let radioName = radio?.name ?? name
        let pic = (coverUrl ?? radio?.picUrl ?? song.album?.picUrl)?.httpsURL
        return APISong(
            id: song.id,
            name: name,
            artists: [APIArtistBrief(id: 0, name: hostName, picUrl: djHost?.avatarUrl?.httpsURL)],
            album: APIAlbumBrief(id: radio?.id ?? 0, name: radioName, picUrl: pic),
            duration: duration ?? song.duration ?? 0
        )
    }

    var displayListenerCount: String {
        guard let count = listenerCount, count > 0 else { return "" }
        if count >= 10000 {
            return String(format: "%.1f万人收听", Double(count) / 10000.0)
        }
        return "\(count)次收听"
    }

    var durationText: String {
        let totalSeconds = (duration ?? 0) / 1000
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: APIDJProgram, rhs: APIDJProgram) -> Bool { lhs.id == rhs.id }
}

struct APIDJMainSong: Codable, Identifiable, Hashable {
    let id: Int
    let name: String?
    let duration: Int?
    let artists: [APIArtistBrief]?
    let album: APIAlbumBrief?
}

struct APIDJRadioBrief: Codable, Identifiable, Hashable {
    let id: Int?
    let name: String?
    let picUrl: String?

    var displayCover: String? {
        picUrl?.httpsURL
    }
}

struct DJBannerResponse: Codable {
    let data: [APIDJBanner]?
    let code: Int?
}

struct DJRecommendResponse: Codable {
    let djRadios: [APIDJRadio]?
    let code: Int?
}

struct DJProgramToplistResponse: Codable {
    let toplist: [APIDJToplistItem]?
    let code: Int?
}

struct DJCategoryResponse: Codable {
    let categories: [APIDJCategory]?
    let code: Int?
}

struct DJDetailResponse: Codable {
    let data: APIDJRadio?
    let code: Int?
}

struct DJProgramResponse: Codable {
    let programs: [APIDJProgram]?
    let count: Int?
    let code: Int?
}

struct DJProgramDetailResponse: Codable {
    let program: APIDJProgram?
    let code: Int?
}
