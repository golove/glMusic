package com.golove.glmusic.network

import com.golove.glmusic.data.prefs.AppPreferences
import com.golove.glmusic.model.AccountProfile
import com.golove.glmusic.model.HotSearchItem
import com.golove.glmusic.model.LyricParser
import com.golove.glmusic.model.NCMAlbum
import com.golove.glmusic.model.NCMArtist
import com.golove.glmusic.model.NCMBanner
import com.golove.glmusic.model.NCMFormatters
import com.golove.glmusic.model.NCMPlaylist
import com.golove.glmusic.model.NCMRawLyrics
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.model.NCMToplist
import com.golove.glmusic.model.ParsedLyrics
import com.golove.glmusic.model.PlaylistCategoryGroup
import com.golove.glmusic.model.PlaylistCategoryTag
import com.golove.glmusic.model.PlaylistDetailResult
import com.golove.glmusic.model.QRLoginStatus
import com.golove.glmusic.model.SearchResultPage
import com.golove.glmusic.model.SearchSuggestItem
import com.golove.glmusic.model.SongPlayInfo
import com.golove.glmusic.model.SoundQuality
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.longOrNull

class NCMService(
    val client: NCMClient,
    private val preferences: AppPreferences,
    private val unblockManager: UnblockManager = UnblockManager()
) {
    private val _accountProfile = MutableStateFlow<AccountProfile?>(null)
    val accountProfile: StateFlow<AccountProfile?> = _accountProfile.asStateFlow()

    val isLoggedIn: Boolean
        get() = _accountProfile.value != null || client.hasAuthCookie()

    // MARK: - Discover

    suspend fun fetchBanners(): List<NCMBanner> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/v2/banner/get",
            data = mapOf("clientType" to "android"),
            crypto = CryptoMode.EAPI
        )
        val banners = resp.body.objArray("banners")
        return banners.mapIndexedNotNull { index, obj -> parseBanner(obj, index) }
    }

    suspend fun fetchPersonalizedPlaylists(limit: Int = 12): List<NCMPlaylist> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/personalized/playlist",
            data = mapOf(
                "limit" to limit,
                "offset" to 0,
                "total" to true,
                "n" to 1000
            ),
            crypto = CryptoMode.WEAPI
        )
        return resp.body.objArray("result").mapNotNull(::parsePlaylist)
    }

    suspend fun fetchPersonalizedNewSongs(limit: Int = 12): List<NCMSong> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/personalized/newsong",
            data = mapOf(
                "type" to "recommend",
                "limit" to limit,
                "offset" to 0,
                "areaId" to 0
            ),
            crypto = CryptoMode.WEAPI
        )
        val list = resp.body.objArray("result").ifEmpty { resp.body.objArray("data") }
        return list.mapNotNull(::parseSong)
    }

    suspend fun fetchNewestAlbums(): List<NCMAlbum> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/discovery/newAlbum",
            data = emptyMap(),
            crypto = CryptoMode.WEAPI
        )
        return resp.body.objArray("albums").mapNotNull(::parseAlbum)
    }

    suspend fun fetchTopSongs(areaId: Int = 0): List<NCMSong> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/v1/discovery/new/songs",
            data = mapOf(
                "areaId" to areaId,
                "total" to true
            ),
            crypto = CryptoMode.WEAPI
        )
        val list = resp.body.objArray("data").ifEmpty { resp.body.objArray("result") }
        return list.mapNotNull(::parseSong)
    }

    suspend fun fetchNewAlbums(
        area: String = "ALL",
        limit: Int = 30,
        offset: Int = 0
    ): Pair<List<NCMAlbum>, Int> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/album/new",
            data = mapOf(
                "area" to area,
                "limit" to limit,
                "offset" to offset,
                "total" to true
            ),
            crypto = CryptoMode.WEAPI
        )
        val list = resp.body.objArray("albums").ifEmpty { resp.body.objArray("monthData") }
        val albums = list.mapNotNull(::parseAlbum)
        val total = resp.body.intVal("total") ?: albums.size
        return albums to total
    }

    suspend fun fetchHotPlaylistTags(): List<PlaylistCategoryTag> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/playlist/hottags",
            data = emptyMap(),
            crypto = CryptoMode.WEAPI
        )
        return resp.body.objArray("tags").mapNotNull(::parseCategoryTag)
    }

    suspend fun fetchPlaylistCategories(): List<PlaylistCategoryGroup> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/playlist/catalogue",
            data = emptyMap(),
            crypto = CryptoMode.EAPI
        )
        val catMap = mutableMapOf<Int, String>()
        (resp.body["categories"] as? JsonObject)?.forEach { (k, v) ->
            val intKey = k.toIntOrNull()
            val title = (v as? JsonPrimitive)?.content
            if (intKey != null && !title.isNullOrBlank()) {
                catMap[intKey] = title
            }
        }
        val tags = resp.body.objArray("sub").mapNotNull(::parseCategoryTag)
        return tags.groupBy { it.category }
            .toSortedMap()
            .map { (catId, groupTags) ->
                PlaylistCategoryGroup(
                    categoryId = catId,
                    title = catMap[catId] ?: "分类 $catId",
                    tags = groupTags
                )
            }
    }

    suspend fun fetchTopPlaylists(
        cat: String = "全部",
        order: String = "hot",
        limit: Int = 30,
        offset: Int = 0
    ): Pair<List<NCMPlaylist>, Boolean> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/playlist/list",
            data = mapOf(
                "cat" to cat,
                "order" to order,
                "limit" to limit,
                "offset" to offset,
                "total" to true
            ),
            crypto = CryptoMode.WEAPI
        )
        val list = resp.body.objArray("playlists").mapNotNull(::parsePlaylist)
        val more = resp.body.boolVal("more") ?: false
        if (list.isEmpty() && order == "new") {
            val fb = client.request(
                uri = "/api/playlist/category/list",
                data = mapOf(
                    "cat" to cat,
                    "limit" to limit,
                    "offset" to offset,
                    "newStyle" to true
                ),
                crypto = CryptoMode.EAPI
            )
            val fallbackItems = fb.body.objArray("playlists")
                .mapNotNull(::parsePlaylist)
                .sortedByDescending { it.updateTimeMs }
            return fallbackItems to fallbackItems.isNotEmpty()
        }
        return list to more
    }

    suspend fun fetchHighqualityPlaylists(
        cat: String = "全部",
        limit: Int = 30,
        lastTime: Long = 0L
    ): Triple<List<NCMPlaylist>, Boolean, Long> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/playlist/highquality/list",
            data = mapOf(
                "cat" to cat,
                "limit" to limit,
                "offset" to 0,
                "lasttime" to lastTime,
                "total" to true
            ),
            crypto = CryptoMode.WEAPI
        )
        val items = resp.body.objArray("playlists").mapNotNull(::parsePlaylist)
        val more = resp.body.boolVal("more") ?: false
        val nextLastTime = resp.body.longVal("lasttime") ?: 0L
        return Triple(items, more, nextLastTime)
    }

    suspend fun fetchToplists(): List<NCMToplist> {
        client.ensureAnonymousSession()
        val detailResp = runCatching {
            client.request(
                uri = "/api/toplist/detail",
                data = emptyMap(),
                crypto = CryptoMode.WEAPI
            )
        }.getOrNull()

        val detailList = detailResp?.body?.objArray("list").orEmpty()
        if (detailList.isNotEmpty()) {
            return detailList.mapNotNull(::parseToplist)
        }

        val fallback = client.request(
            uri = "/api/toplist",
            data = emptyMap(),
            crypto = CryptoMode.EAPI
        )
        return fallback.body.objArray("list").mapNotNull(::parseToplist)
    }

    // MARK: - Detail

    suspend fun fetchPlaylistDetail(id: Long): PlaylistDetailResult {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/v6/playlist/detail",
            data = mapOf(
                "id" to id,
                "n" to 100000,
                "s" to 8
            ),
            crypto = CryptoMode.EAPI
        )
        val playlistObj = resp.body["playlist"] as? JsonObject
            ?: return PlaylistDetailResult(null, emptyList(), emptyList())

        val playlist = parsePlaylist(playlistObj)
        var tracks = playlistObj.objArray("tracks").mapNotNull(::parseSong)
        val allTrackIds = playlistObj.objArray("trackIds").mapNotNull { it.longVal("id") }

        if (tracks.isEmpty() && allTrackIds.isNotEmpty()) {
            tracks = fetchSongsByIds(allTrackIds.take(100))
        }
        return PlaylistDetailResult(
            playlist = playlist,
            tracks = tracks,
            allTrackIds = allTrackIds
        )
    }

    suspend fun fetchSongsByIds(ids: List<Long>): List<NCMSong> {
        if (ids.isEmpty()) return emptyList()
        client.ensureAnonymousSession()
        val results = mutableListOf<NCMSong>()
        for (chunk in ids.chunked(100)) {
            val cParam = "[" + chunk.joinToString(",") { "{\"id\":$it}" } + "]"
            val resp = client.request(
                uri = "/api/v3/song/detail",
                data = mapOf("c" to cParam),
                crypto = CryptoMode.WEAPI
            )
            results += resp.body.objArray("songs").mapNotNull(::parseSong)
        }
        return results
    }

    suspend fun fetchAlbumDetail(id: Long): Pair<NCMAlbum?, List<NCMSong>> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/v1/album/$id",
            data = emptyMap(),
            crypto = CryptoMode.WEAPI
        )
        val albumObj = resp.body["album"] as? JsonObject
        val album = albumObj?.let(::parseAlbum)
        val songs = resp.body.objArray("songs").mapNotNull(::parseSong)
        return album to songs
    }

    suspend fun fetchArtistDetail(id: Long): Triple<NCMArtist?, String, List<NCMSong>> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/v1/artist/$id",
            data = emptyMap(),
            crypto = CryptoMode.WEAPI
        )
        val artistObj = resp.body["artist"] as? JsonObject
        val artist = artistObj?.let(::parseArtist)
        val briefDesc = artistObj?.strVal("briefDesc").orEmpty()
        val hotSongs = resp.body.objArray("hotSongs").mapNotNull(::parseSong)
        return Triple(artist, briefDesc, hotSongs)
    }

    suspend fun fetchArtistAlbums(
        id: Long,
        limit: Int = 30,
        offset: Int = 0
    ): Pair<List<NCMAlbum>, Boolean> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/artist/albums/$id",
            data = mapOf(
                "limit" to limit,
                "offset" to offset,
                "total" to true
            ),
            crypto = CryptoMode.WEAPI
        )
        val albums = resp.body.objArray("hotAlbums").mapNotNull(::parseAlbum)
        val more = resp.body.boolVal("more") ?: false
        return albums to (more && albums.isNotEmpty())
    }

    // MARK: - Search

    suspend fun fetchDefaultSearchKeyword(): Pair<String, String> {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/search/defaultkeyword/get",
            data = emptyMap(),
            crypto = CryptoMode.EAPI
        )
        val dataObj = resp.body["data"] as? JsonObject
        val show = dataObj?.strVal("showKeyword")?.trim().orEmpty()
        val real = dataObj?.strVal("realkeyword")?.trim().orEmpty()
        return (show.ifEmpty { real }) to (real.ifEmpty { show })
    }

    suspend fun fetchHotSearch(): List<HotSearchItem> {
        client.ensureAnonymousSession()
        val detailResp = runCatching {
            client.request(
                uri = "/api/hotsearchlist/get",
                data = emptyMap(),
                crypto = CryptoMode.WEAPI
            )
        }.getOrNull()
        val dataList = detailResp?.body?.objArray("data").orEmpty()
        if (dataList.isNotEmpty()) {
            return dataList.mapIndexedNotNull { index, obj -> parseHotSearchItem(obj, index + 1) }
        }

        val fallback = client.request(
            uri = "/api/search/hot",
            data = mapOf("type" to 1111),
            crypto = CryptoMode.EAPI
        )
        val resultObj = fallback.body["result"] as? JsonObject
        return resultObj?.objArray("hots").orEmpty()
            .mapIndexedNotNull { index, obj -> parseHotSearchItem(obj, index + 1) }
    }

    suspend fun fetchSearchSuggest(keyword: String): List<SearchSuggestItem> {
        val trimmed = keyword.trim()
        if (trimmed.isEmpty()) return emptyList()
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/search/suggest/mobile",
            data = mapOf("s" to trimmed),
            crypto = CryptoMode.WEAPI
        )
        val resultObj = resp.body["result"] as? JsonObject
        return resultObj?.objArray("allMatch").orEmpty().mapNotNull(::parseSearchSuggest)
    }

    suspend fun searchSongs(
        keyword: String,
        limit: Int = 30,
        offset: Int = 0
    ): SearchResultPage<NCMSong> {
        client.ensureAnonymousSession()
        val resp = cloudSearch(keyword = keyword, type = 1, limit = limit, offset = offset)
        val result = resp.body["result"] as? JsonObject ?: JsonObject(emptyMap())
        val items = result.objArray("songs").mapNotNull(::parseSong)
        val total = result.intVal("songCount") ?: items.size
        return SearchResultPage(
            items = items,
            hasMore = offset + items.size < total && items.isNotEmpty(),
            total = total
        )
    }

    suspend fun searchPlaylists(
        keyword: String,
        limit: Int = 30,
        offset: Int = 0
    ): SearchResultPage<NCMPlaylist> {
        client.ensureAnonymousSession()
        val resp = cloudSearch(keyword = keyword, type = 1000, limit = limit, offset = offset)
        val result = resp.body["result"] as? JsonObject ?: JsonObject(emptyMap())
        val items = result.objArray("playlists").mapNotNull(::parsePlaylist)
        val total = result.intVal("playlistCount") ?: items.size
        return SearchResultPage(
            items = items,
            hasMore = offset + items.size < total && items.isNotEmpty(),
            total = total
        )
    }

    suspend fun searchAlbums(
        keyword: String,
        limit: Int = 30,
        offset: Int = 0
    ): SearchResultPage<NCMAlbum> {
        client.ensureAnonymousSession()
        val resp = cloudSearch(keyword = keyword, type = 10, limit = limit, offset = offset)
        val result = resp.body["result"] as? JsonObject ?: JsonObject(emptyMap())
        val items = result.objArray("albums").mapNotNull(::parseAlbum)
        val total = result.intVal("albumCount") ?: items.size
        return SearchResultPage(
            items = items,
            hasMore = offset + items.size < total && items.isNotEmpty(),
            total = total
        )
    }

    suspend fun searchArtists(
        keyword: String,
        limit: Int = 30,
        offset: Int = 0
    ): SearchResultPage<NCMArtist> {
        client.ensureAnonymousSession()
        val resp = cloudSearch(keyword = keyword, type = 100, limit = limit, offset = offset)
        val result = resp.body["result"] as? JsonObject ?: JsonObject(emptyMap())
        val items = result.objArray("artists").mapNotNull(::parseArtist)
        val total = result.intVal("artistCount") ?: items.size
        return SearchResultPage(
            items = items,
            hasMore = offset + items.size < total && items.isNotEmpty(),
            total = total
        )
    }

    private suspend fun cloudSearch(
        keyword: String,
        type: Int,
        limit: Int,
        offset: Int
    ): APIResponse = client.request(
        uri = "/api/cloudsearch/pc",
        data = mapOf(
            "s" to keyword,
            "type" to type,
            "limit" to limit,
            "offset" to offset,
            "total" to true
        ),
        crypto = CryptoMode.EAPI
    )

    // MARK: - Playback & Lyrics

    fun invalidatePlayUrlCache(songId: Long) {
        unblockManager.invalidate(songId)
    }

    fun clearUnblockCache() {
        unblockManager.clearCache()
    }

    suspend fun fetchSongPlayInfo(
        song: NCMSong,
        preferredQuality: SoundQuality? = null
    ): SongPlayInfo? {
        val songId = song.onlineSongId ?: song.id
        if (songId <= 0L) return null

        client.ensureAnonymousSession()
        val chosenQuality = preferredQuality ?: preferences.soundQualityFlow.first()

        var resolved = resolveSongPlayInfoForQuality(song, songId, chosenQuality)

        // 与 Mac 版同步：原音质为空或仅拿到试听时降级 standard 完整重试，standard 为空则保留原试听兜底
        if ((resolved == null || resolved.isFreeTrial) && chosenQuality != SoundQuality.STANDARD) {
            val trialFallback = resolved
            val standardResolved = resolveSongPlayInfoForQuality(song, songId, SoundQuality.STANDARD)
            resolved = standardResolved ?: trialFallback
        }

        return resolved
    }

    private suspend fun resolveSongPlayInfoForQuality(
        song: NCMSong,
        songId: Long,
        quality: SoundQuality
    ): SongPlayInfo? {
        // 1. Official song/enhance/player/url/v1 at requested quality
        val v1Resp = runCatching { requestSongUrlV1(songId, quality) }.getOrNull()
        val officialInfo = v1Resp?.let(::extractPlayInfo)
        val isSnippet = officialInfo == null || officialInfo.isFreeTrial
        if (!isSnippet) {
            return officialInfo
        }

        // 2. Smart unblock pipeline (Custom -> 七零喵 -> GD -> Kuwo/OuterCDN) with URL + duration validation
        val autoUnblock = preferences.autoUnblockEnabledFlow.first()
        if (autoUnblock) {
            var resolvedTitle = song.name.trim()
            var resolvedArtist = song.artistsText.trim()
            var resolvedDurationSec = (song.durationMs / 1000L).toInt()
            if (resolvedTitle.isEmpty() || resolvedArtist.isEmpty() || resolvedDurationSec <= 0) {
                runCatching { fetchSongsByIds(listOf(songId)).firstOrNull() }.getOrNull()?.let { detail ->
                    if (resolvedTitle.isEmpty()) resolvedTitle = detail.name
                    if (resolvedArtist.isEmpty()) resolvedArtist = detail.artistsText
                    if (resolvedDurationSec <= 0) resolvedDurationSec = (detail.durationMs / 1000L).toInt()
                }
            }

            val customSources = preferences.customUnblockSourcesFlow.first()
            val qlmSource = preferences.qlmSourceEnabledFlow.first()
            val smartKuwo = preferences.smartKuwoEnabledFlow.first()
            val gdSource = preferences.gdSourceEnabledFlow.first()

            val unblocked = unblockManager.resolve(
                songId = songId,
                title = resolvedTitle,
                artist = resolvedArtist,
                durationSec = resolvedDurationSec,
                preferredQuality = quality,
                customSources = customSources,
                qlmSourceEnabled = qlmSource,
                smartKuwoEnabled = smartKuwo,
                gdSourceEnabled = gdSource
            )
            if (unblocked != null) return unblocked
        }

        // 3. Legacy song/enhance/player/url fallback when V1 + unblock returned empty URL
        if (officialInfo == null) {
            val legacyResp = runCatching {
                client.request(
                    uri = "/api/song/enhance/player/url",
                    data = mapOf(
                        "ids" to "[\"$songId\"]",
                        "br" to 320000
                    ),
                    crypto = CryptoMode.EAPI
                )
            }.getOrNull()
            val legacyInfo = legacyResp?.let(::extractPlayInfo)
            if (legacyInfo != null) {
                return legacyInfo
            }
        }

        // 4. Return official free-trial snippet if nothing else succeeded
        return officialInfo
    }

    private suspend fun requestSongUrlV1(songId: Long, quality: SoundQuality): APIResponse =
        client.request(
            uri = "/api/song/enhance/player/url/v1",
            data = mapOf(
                "ids" to "[$songId]",
                "level" to quality.rawValue,
                "encodeType" to "flac"
            ),
            crypto = CryptoMode.EAPI
        )

    suspend fun fetchRawLyrics(songId: Long): NCMRawLyrics? {
        client.ensureAnonymousSession()
        val newResp = runCatching {
            client.request(
                uri = "/api/song/lyric/v1",
                data = mapOf(
                    "id" to songId,
                    "cp" to false,
                    "tv" to 0,
                    "lv" to 0,
                    "rv" to 0,
                    "kv" to 0,
                    "yv" to 0,
                    "ytv" to 0,
                    "yrv" to 0
                ),
                crypto = CryptoMode.EAPI
            )
        }.getOrNull()

        if (newResp != null) {
            val lrc = (newResp.body["lrc"] as? JsonObject)?.strVal("lyric").orEmpty()
            val tlyric = (newResp.body["tlyric"] as? JsonObject)?.strVal("lyric")
            val yrc = (newResp.body["yrc"] as? JsonObject)?.strVal("lyric")
            val raw = NCMRawLyrics(lrc = lrc, tlyric = tlyric, yrc = yrc)
            if (!raw.isEmpty) return raw
        }

        val fallbackResp = client.request(
            uri = "/api/song/lyric",
            data = mapOf(
                "id" to songId,
                "tv" to -1,
                "lv" to -1,
                "rv" to -1,
                "kv" to -1,
                "_nmclfl" to 1
            ),
            crypto = CryptoMode.EAPI
        )
        val lrc = (fallbackResp.body["lrc"] as? JsonObject)?.strVal("lyric").orEmpty()
        val tlyric = (fallbackResp.body["tlyric"] as? JsonObject)?.strVal("lyric")
        val raw = NCMRawLyrics(lrc = lrc, tlyric = tlyric)
        return if (raw.isEmpty) null else raw
    }

    suspend fun fetchParsedLyrics(songId: Long): ParsedLyrics =
        fetchRawLyrics(songId)?.toParsedLyrics() ?: ParsedLyrics.EMPTY

    suspend fun fetchLyricsForSong(song: NCMSong): ParsedLyrics {
        song.onlineSongId?.let { onlineId ->
            return fetchParsedLyrics(onlineId)
        }
        val title = song.name.trim()
        if (title.isEmpty()) return ParsedLyrics.EMPTY
        val artist = song.artistsText.trim()
        val useArtist = artist.isNotEmpty() && artist != "未知歌手" && !artist.equals("unknown", ignoreCase = true)
        val query = if (useArtist) "$title $artist" else title
        val page = searchSongs(keyword = query, limit = 8, offset = 0)
        val matched = LyricParser.pickBestMatchingSong(
            title = title,
            artist = artist,
            durationMs = song.durationMs,
            candidates = page.items
        ) ?: return ParsedLyrics.EMPTY
        return fetchParsedLyrics(matched.id)
    }

    // MARK: - Account

    suspend fun createQRLoginKey(): String {
        client.ensureAnonymousSession()
        val resp = client.request(
            uri = "/api/login/qrcode/unikey",
            data = mapOf("type" to 3),
            crypto = CryptoMode.EAPI
        )
        val unikey = resp.body.strVal("unikey")
            ?: (resp.body["data"] as? JsonObject)?.strVal("unikey")
            ?: ""
        if (unikey.isEmpty()) {
            throw NCMException(-1, "未能获取登录二维码 Key", resp.body)
        }
        return unikey
    }

    fun buildQRLoginUrl(key: String): String =
        "https://music.163.com/login?codekey=$key"

    suspend fun checkQRLogin(key: String): QRLoginStatus {
        val resp = client.request(
            uri = "/api/login/qrcode/client/login",
            data = mapOf("key" to key, "type" to 3),
            crypto = CryptoMode.EAPI
        )
        return when (resp.body.intVal("code") ?: 0) {
            800 -> QRLoginStatus.Expired
            801 -> QRLoginStatus.WaitingForScan
            802 -> QRLoginStatus.WaitingForConfirm(resp.body.strVal("nickname"))
            803 -> {
                val cookieStr = resp.body.strVal("cookie").orEmpty()
                if (cookieStr.isNotEmpty()) {
                    client.setCookie(cookieStr)
                }
                unblockManager.clearCache()
                fetchAccountProfile()
                QRLoginStatus.Succeeded(cookieStr)
            }
            else -> QRLoginStatus.WaitingForScan
        }
    }

    suspend fun fetchAccountProfile(): AccountProfile? {
        if (!client.hasAuthCookie()) {
            // Ensure persisted cookie is loaded if present
            val saved = preferences.getAuthCookie()
            if (saved.isNotBlank()) {
                client.setCookie(saved)
            }
        }
        if (!client.hasAuthCookie()) {
            _accountProfile.value = null
            return null
        }
        val resp = client.request(
            uri = "/api/w/nuser/account/get",
            data = emptyMap(),
            crypto = CryptoMode.WEAPI
        )
        val parsed = parseAccountProfile(resp.body)
        _accountProfile.value = parsed
        return parsed
    }

    suspend fun loginWithCookieString(rawCookie: String): AccountProfile {
        val trimmed = rawCookie.trim()
        require(trimmed.isNotEmpty()) { "Cookie 不能为空" }
        val normalized = if (trimmed.contains('=')) trimmed else "MUSIC_U=$trimmed"
        val probeClient = NCMClient(preferences = null, httpClient = client.httpClient)
        probeClient.setCookie(normalized)
        val resp = probeClient.request(
            uri = "/api/w/nuser/account/get",
            data = emptyMap(),
            crypto = CryptoMode.WEAPI
        )
        val profile = parseAccountProfile(resp.body)
            ?: throw NCMException(-1, "Cookie 无效或已过期，未能识别账号信息")
        client.setCookie(normalized)
        unblockManager.clearCache()
        _accountProfile.value = profile
        return profile
    }

    suspend fun logout() {
        runCatching {
            client.request(uri = "/api/logout", data = emptyMap(), crypto = CryptoMode.EAPI)
        }
        client.clearCookies()
        unblockManager.clearCache()
        _accountProfile.value = null
    }

    suspend fun fetchUserPlaylists(uid: Long): Pair<List<NCMPlaylist>, List<NCMPlaylist>> {
        client.ensureAnonymousSession()
        val created = mutableListOf<NCMPlaylist>()
        val subscribed = mutableListOf<NCMPlaylist>()
        var offset = 0
        val pageSize = 100
        while (true) {
            val resp = client.request(
                uri = "/api/user/playlist",
                data = mapOf(
                    "uid" to uid,
                    "limit" to pageSize,
                    "offset" to offset,
                    "includeVideo" to true
                ),
                crypto = CryptoMode.WEAPI
            )
            val list = resp.body.objArray("playlist")
            for (item in list) {
                val playlist = parsePlaylist(item) ?: continue
                if (item.boolVal("subscribed") == true) {
                    subscribed += playlist
                } else {
                    created += playlist
                }
            }
            val more = resp.body.boolVal("more") ?: false
            if (!more || list.size < pageSize) break
            offset += pageSize
        }
        return created to subscribed
    }

    // MARK: - JSON Parsing

    private fun extractPlayInfo(response: APIResponse): SongPlayInfo? {
        val first = response.body.objArray("data").firstOrNull() ?: return null
        val urlStr = first.strVal("url")?.trim().orEmpty()
        if (urlStr.isEmpty()) return null

        val secureUrl = NCMFormatters.httpsUrl(urlStr) ?: return null
        val freeTrialObj = first["freeTrialInfo"]?.takeIf { it !is JsonNull } as? JsonObject
        val freeTimeObj = first["freeTimeTrialPrivilege"] as? JsonObject
        val remainTime = freeTimeObj?.intVal("remainTime") ?: 0
        val hasTrial = (first["freeTrialInfo"] != null && first["freeTrialInfo"] !is JsonNull) || remainTime > 0

        val trialSeconds = if (freeTrialObj != null) {
            val start = freeTrialObj.intVal("start")
            val end = freeTrialObj.intVal("end")
            if (start != null && end != null && end > start) end - start else remainTime.takeIf { it > 0 }
        } else {
            remainTime.takeIf { it > 0 }
        }

        return SongPlayInfo(
            url = secureUrl,
            isUnblocked = false,
            sourcePlatform = null,
            isFreeTrial = hasTrial,
            freeTrialSeconds = trialSeconds
        )
    }

    private fun parseBanner(dict: JsonObject, index: Int): NCMBanner? {
        val img = dict.strVal("imageUrl") ?: dict.strVal("pic") ?: return null
        if (img.isEmpty()) return null
        val targetId = dict.longVal("targetId") ?: 0L
        val targetType = dict.intVal("targetType") ?: 0
        val bannerId = dict.strVal("bannerId") ?: "$targetType-$targetId-$index"
        return NCMBanner(
            id = bannerId,
            imageUrlString = img,
            typeTitle = dict.strVal("typeTitle").orEmpty(),
            titleColor = dict.strVal("titleColor") ?: "red",
            targetId = targetId,
            targetType = targetType,
            urlString = dict.strVal("url")
        )
    }

    private fun parseSong(dict: JsonObject): NCMSong? {
        val outerPic = dict.strVal("picUrl")
        val songObj = (dict["song"] as? JsonObject) ?: dict
        val id = songObj.longVal("id")?.takeIf { it > 0L } ?: return null

        val name = songObj.strVal("name") ?: dict.strVal("name") ?: "未知歌曲"
        val artistList = songObj.objArray("ar").ifEmpty { songObj.objArray("artists") }
        val artists = artistList.mapNotNull { it.strVal("name") }.joinToString(" / ")
        val firstArtistId = artistList.firstNotNullOfOrNull { it.longVal("id")?.takeIf { aid -> aid > 0L } }

        val albumObj = (songObj["al"] as? JsonObject) ?: (songObj["album"] as? JsonObject)
        val albumName = albumObj?.strVal("name").orEmpty()
        val albumId = albumObj?.longVal("id") ?: 0L
        val cover = albumObj?.strVal("picUrl")
            ?: outerPic
            ?: songObj.strVal("picUrl")
            ?: ""

        val durationMs = songObj.longVal("dt") ?: songObj.longVal("duration") ?: 0L
        val mvId = songObj.longVal("mv") ?: songObj.longVal("mvid") ?: 0L
        val fee = songObj.intVal("fee") ?: 0
        val reason = songObj.strVal("reason") ?: dict.strVal("reason")

        return NCMSong(
            id = id,
            name = name,
            artistsText = artists.ifEmpty { "未知歌手" },
            primaryArtistId = firstArtistId,
            albumName = albumName,
            albumId = albumId,
            coverUrlString = cover,
            durationMs = durationMs,
            mvId = mvId,
            fee = fee,
            reason = reason
        )
    }

    private fun parsePlaylist(dict: JsonObject): NCMPlaylist? {
        val id = dict.longVal("id")?.takeIf { it > 0L } ?: return null
        val tags = (dict["tags"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content }.orEmpty()
        val creator = (dict["creator"] as? JsonObject)?.strVal("nickname")
        return NCMPlaylist(
            id = id,
            name = dict.strVal("name") ?: "未知歌单",
            coverUrlString = dict.strVal("coverImgUrl") ?: dict.strVal("picUrl") ?: "",
            playCount = dict.longVal("playCount") ?: dict.longVal("playcount") ?: 0L,
            trackCount = dict.intVal("trackCount") ?: 0,
            copywriter = dict.strVal("copywriter"),
            description = dict.strVal("description"),
            creatorName = creator,
            tags = tags,
            updateFrequency = dict.strVal("updateFrequency"),
            updateTimeMs = dict.longVal("updateTime") ?: dict.longVal("createTime") ?: 0L
        )
    }

    private fun parseToplist(dict: JsonObject): NCMToplist? {
        val id = dict.longVal("id")?.takeIf { it > 0L } ?: return null
        val previews = dict.objArray("tracks").mapNotNull { track ->
            val first = track.strVal("first") ?: return@mapNotNull null
            val second = track.strVal("second") ?: return@mapNotNull null
            first to second
        }
        return NCMToplist(
            id = id,
            name = dict.strVal("name") ?: "未知榜单",
            coverUrlString = dict.strVal("coverImgUrl") ?: dict.strVal("picUrl") ?: "",
            playCount = dict.longVal("playCount") ?: dict.longVal("playcount") ?: 0L,
            trackCount = dict.intVal("trackCount") ?: 0,
            updateFrequency = dict.strVal("updateFrequency"),
            description = dict.strVal("description"),
            previewTracks = previews,
            updateTimeMs = dict.longVal("updateTime") ?: dict.longVal("createTime") ?: 0L
        )
    }

    private fun parseAlbum(dict: JsonObject): NCMAlbum? {
        val id = dict.longVal("id")?.takeIf { it > 0L } ?: return null
        val artistObj = dict["artist"] as? JsonObject
        val artistSingle = artistObj?.strVal("name")
        val artistSingleId = artistObj?.longVal("id")
        val artistList = dict.objArray("artists")
        val artistArrayName = artistList.mapNotNull { it.strVal("name") }.joinToString(" / ")
        val firstArtistId = artistList.firstNotNullOfOrNull { it.longVal("id")?.takeIf { aid -> aid > 0L } }
        val artistName = artistArrayName.ifEmpty { artistSingle.orEmpty() }.ifEmpty { "未知歌手" }

        return NCMAlbum(
            id = id,
            name = dict.strVal("name") ?: "未知专辑",
            artistId = artistSingleId?.takeIf { it > 0L } ?: firstArtistId,
            artistName = artistName,
            coverUrlString = dict.strVal("picUrl") ?: dict.strVal("blurPicUrl") ?: "",
            publishTimeMs = dict.longVal("publishTime") ?: 0L,
            size = dict.intVal("size") ?: 0,
            company = dict.strVal("company"),
            description = dict.strVal("description")
        )
    }

    private fun parseArtist(dict: JsonObject): NCMArtist? {
        val id = dict.longVal("id")?.takeIf { it > 0L } ?: return null
        val aliases = (dict["alias"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content }.orEmpty()
        return NCMArtist(
            id = id,
            name = dict.strVal("name") ?: "未知歌手",
            aliasText = aliases.joinToString(" / "),
            avatarUrlString = dict.strVal("picUrl") ?: dict.strVal("img1v1Url") ?: dict.strVal("avatar") ?: "",
            albumSize = dict.intVal("albumSize") ?: 0,
            musicSize = dict.intVal("musicSize") ?: 0,
            mvSize = dict.intVal("mvSize") ?: 0
        )
    }

    private fun parseCategoryTag(dict: JsonObject): PlaylistCategoryTag? {
        val name = dict.strVal("name")?.takeIf { it.isNotEmpty() } ?: return null
        return PlaylistCategoryTag(
            name = name,
            category = dict.intVal("category") ?: 0,
            isHot = dict.boolVal("hot") ?: false
        )
    }

    private fun parseHotSearchItem(dict: JsonObject, rank: Int): HotSearchItem? {
        val word = dict.strVal("searchWord") ?: dict.strVal("first") ?: return null
        if (word.isEmpty()) return null
        return HotSearchItem(
            rank = rank,
            searchWord = word,
            score = dict.intVal("score") ?: 0,
            content = dict.strVal("content").orEmpty(),
            iconType = dict.intVal("iconType") ?: 0
        )
    }

    private fun parseSearchSuggest(dict: JsonObject): SearchSuggestItem? {
        val keyword = dict.strVal("keyword")?.takeIf { it.isNotEmpty() } ?: return null
        val category = when (dict.intVal("type") ?: 0) {
            1 -> "单曲"
            10 -> "专辑"
            100 -> "歌手"
            1000 -> "歌单"
            else -> "相关"
        }
        return SearchSuggestItem(keyword = keyword, category = category)
    }

    private fun parseAccountProfile(body: JsonObject): AccountProfile? {
        val accountObj = body["account"] as? JsonObject
        val profileObj = body["profile"] as? JsonObject
        val profileUid = profileObj?.longVal("userId")
        if (profileObj != null && profileUid != null && profileUid > 0L) {
            val vipType = profileObj.intVal("vipType") ?: accountObj?.intVal("vipType") ?: 0
            return AccountProfile(
                userId = profileUid,
                nickname = profileObj.strVal("nickname") ?: "网易云用户",
                avatarUrlString = profileObj.strVal("avatarUrl").orEmpty(),
                vipType = vipType
            )
        }
        val accountUid = accountObj?.longVal("id")
        if (accountObj != null && accountUid != null && accountUid > 0L) {
            return AccountProfile(
                userId = accountUid,
                nickname = "用户 $accountUid",
                avatarUrlString = "",
                vipType = accountObj.intVal("vipType") ?: 0
            )
        }
        return null
    }

    // MARK: - JsonObject Helpers

    private fun JsonObject.objArray(key: String): List<JsonObject> =
        (this[key] as? JsonArray)?.mapNotNull { it as? JsonObject }.orEmpty()

    private fun JsonObject.strVal(key: String): String? {
        val prim = this[key] as? JsonPrimitive ?: return null
        if (this[key] is JsonNull) return null
        if (!prim.isString && prim.content == "null") return null
        return prim.content
    }

    private fun JsonObject.intVal(key: String): Int? {
        val prim = this[key] as? JsonPrimitive ?: return null
        return prim.intOrNull ?: prim.content.toDoubleOrNull()?.toInt()
    }

    private fun JsonObject.longVal(key: String): Long? {
        val prim = this[key] as? JsonPrimitive ?: return null
        return prim.longOrNull ?: prim.content.toDoubleOrNull()?.toLong()
    }

    private fun JsonObject.boolVal(key: String): Boolean? {
        val prim = this[key] as? JsonPrimitive ?: return null
        return prim.booleanOrNull
    }
}
