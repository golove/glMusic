package com.golove.glmusic.ui.screens.discover

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import com.golove.glmusic.AppContainer
import com.golove.glmusic.model.NCMAlbum
import com.golove.glmusic.model.NCMBanner
import com.golove.glmusic.model.NCMPlaylist
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.model.NCMToplist
import com.golove.glmusic.model.PlaylistCategoryGroup
import com.golove.glmusic.model.PlaylistCategoryTag
import kotlinx.coroutines.async
import kotlinx.coroutines.launch

data class AreaOption(
    val title: String,
    val songAreaId: Int,
    val albumArea: String
)

enum class PlaylistSortMode(val label: String, val orderParam: String) {
    HOT("最热", "hot"),
    NEW("最新", "new"),
    HIGHQUALITY("精品", "highquality")
}

class DiscoverViewModel(
    private val container: AppContainer
) : ViewModel() {

    val areaOptions = listOf(
        AreaOption("全部", 0, "ALL"),
        AreaOption("华语", 7, "ZH"),
        AreaOption("欧美", 96, "EA"),
        AreaOption("韩国", 16, "KR"),
        AreaOption("日本", 8, "JP")
    )

    // Sub-tab 1: 为你推荐
    var banners by mutableStateOf<List<NCMBanner>>(emptyList())
        private set
    var personalizedPlaylists by mutableStateOf<List<NCMPlaylist>>(emptyList())
        private set
    var personalizedNewSongs by mutableStateOf<List<NCMSong>>(emptyList())
        private set
    var newestAlbums by mutableStateOf<List<NCMAlbum>>(emptyList())
        private set
    var recommendLoading by mutableStateOf(false)
        private set
    var recommendRefreshing by mutableStateOf(false)
        private set
    var recommendError by mutableStateOf<String?>(null)
        private set
    private var recommendLoaded = false

    // Sub-tab 2: 新歌
    var newMusicMode by mutableIntStateOf(0) // 0 = 新歌速递, 1 = 新碟上架
        private set
    var selectedAreaIndex by mutableIntStateOf(0)
        private set
    var topSongs by mutableStateOf<List<NCMSong>>(emptyList())
        private set
    var areaAlbums by mutableStateOf<List<NCMAlbum>>(emptyList())
        private set
    var newMusicLoading by mutableStateOf(false)
        private set
    var newMusicError by mutableStateOf<String?>(null)
        private set
    private var lastLoadedSongAreaId: Int? = null
    private var lastLoadedAlbumArea: String? = null

    // Sub-tab 3: 歌单
    var hotTags by mutableStateOf<List<PlaylistCategoryTag>>(emptyList())
        private set
    var categoryGroups by mutableStateOf<List<PlaylistCategoryGroup>>(emptyList())
        private set
    var selectedCategory by mutableStateOf("全部")
        private set
    var selectedSortMode by mutableStateOf(PlaylistSortMode.HOT)
        private set
    var squarePlaylists by mutableStateOf<List<NCMPlaylist>>(emptyList())
        private set
    var squareHasMore by mutableStateOf(false)
        private set
    var squareLoading by mutableStateOf(false)
        private set
    var squareLoadingMore by mutableStateOf(false)
        private set
    var squareError by mutableStateOf<String?>(null)
        private set
    private var squareLastTime = 0L
    private var squareLoadedOnce = false

    // Sub-tab 4: 排行榜
    var toplists by mutableStateOf<List<NCMToplist>>(emptyList())
        private set
    var toplistsLoading by mutableStateOf(false)
        private set
    var toplistsError by mutableStateOf<String?>(null)
        private set
    private var toplistsLoaded = false

    init {
        loadRecommend(force = false)
    }

    fun loadRecommend(force: Boolean = false, isRefresh: Boolean = false) {
        if (recommendLoaded && !force) return
        if (recommendLoading && !isRefresh) return

        viewModelScope.launch {
            if (isRefresh) {
                recommendRefreshing = true
            } else {
                recommendLoading = true
            }
            recommendError = null

            val bDeferred = async { runCatching { container.ncmService.fetchBanners() } }
            val pDeferred = async { runCatching { container.ncmService.fetchPersonalizedPlaylists(12) } }
            val sDeferred = async { runCatching { container.ncmService.fetchPersonalizedNewSongs(12) } }
            val aDeferred = async { runCatching { container.ncmService.fetchNewestAlbums() } }

            val bRes = bDeferred.await()
            val pRes = pDeferred.await()
            val sRes = sDeferred.await()
            val aRes = aDeferred.await()

            bRes.getOrNull()?.let { banners = it }
            pRes.getOrNull()?.let { personalizedPlaylists = it }
            sRes.getOrNull()?.let { personalizedNewSongs = it }
            aRes.getOrNull()?.let { newestAlbums = it }

            val allFailed = bRes.isFailure && pRes.isFailure && sRes.isFailure && aRes.isFailure
            if (allFailed) {
                recommendError = bRes.exceptionOrNull()?.message ?: "加载推荐内容失败，请检查网络连接"
            } else {
                recommendLoaded = true
            }

            recommendLoading = false
            recommendRefreshing = false
        }
    }

    fun ensureNewMusicLoaded() {
        loadNewMusic(force = false)
    }

    fun setNewMusicSubMode(mode: Int) {
        if (newMusicMode == mode) return
        newMusicMode = mode
        loadNewMusic(force = false)
    }

    fun selectArea(index: Int) {
        if (selectedAreaIndex == index) return
        selectedAreaIndex = index
        loadNewMusic(force = false)
    }

    fun loadNewMusic(force: Boolean = true) {
        val option = areaOptions[selectedAreaIndex]
        if (!force) {
            if (newMusicMode == 0 && lastLoadedSongAreaId == option.songAreaId && topSongs.isNotEmpty()) return
            if (newMusicMode == 1 && lastLoadedAlbumArea == option.albumArea && areaAlbums.isNotEmpty()) return
        }

        viewModelScope.launch {
            newMusicLoading = true
            newMusicError = null
            if (newMusicMode == 0) {
                runCatching {
                    container.ncmService.fetchTopSongs(option.songAreaId)
                }.onSuccess {
                    topSongs = it
                    lastLoadedSongAreaId = option.songAreaId
                }.onFailure {
                    newMusicError = it.message ?: "加载新歌失败"
                }
            } else {
                runCatching {
                    container.ncmService.fetchNewAlbums(area = option.albumArea, limit = 30, offset = 0)
                }.onSuccess { (albums, _) ->
                    areaAlbums = albums
                    lastLoadedAlbumArea = option.albumArea
                }.onFailure {
                    newMusicError = it.message ?: "加载新碟失败"
                }
            }
            newMusicLoading = false
        }
    }

    fun ensurePlaylistsLoaded() {
        if (!squareLoadedOnce) {
            loadPlaylistTagsIfNeeded()
            loadPlaylists(reset = true)
        }
    }

    private fun loadPlaylistTagsIfNeeded() {
        if (hotTags.isNotEmpty()) return
        viewModelScope.launch {
            runCatching { container.ncmService.fetchHotPlaylistTags() }
                .onSuccess { hotTags = it }
            runCatching { container.ncmService.fetchPlaylistCategories() }
                .onSuccess { categoryGroups = it }
        }
    }

    fun selectPlaylistCategory(cat: String) {
        if (selectedCategory == cat) return
        selectedCategory = cat
        loadPlaylists(reset = true)
    }

    fun selectPlaylistSort(mode: PlaylistSortMode) {
        if (selectedSortMode == mode) return
        selectedSortMode = mode
        loadPlaylists(reset = true)
    }

    fun loadPlaylists(reset: Boolean) {
        if (reset && squareLoading) return
        if (!reset && (squareLoadingMore || !squareHasMore)) return

        viewModelScope.launch {
            if (reset) {
                squareLoading = true
                squareError = null
                squareLastTime = 0L
            } else {
                squareLoadingMore = true
            }

            val cat = selectedCategory
            val mode = selectedSortMode
            val offset = if (reset) 0 else squarePlaylists.size

            runCatching {
                if (mode == PlaylistSortMode.HIGHQUALITY) {
                    val (items, more, nextLast) = container.ncmService.fetchHighqualityPlaylists(
                        cat = cat,
                        limit = 30,
                        lastTime = if (reset) 0L else squareLastTime
                    )
                    squareLastTime = nextLast
                    items to more
                } else {
                    container.ncmService.fetchTopPlaylists(
                        cat = cat,
                        order = mode.orderParam,
                        limit = 30,
                        offset = offset
                    )
                }
            }.onSuccess { (items, more) ->
                squarePlaylists = if (reset) {
                    items
                } else {
                    (squarePlaylists + items).distinctBy { it.id }
                }
                squareHasMore = more && items.isNotEmpty()
                squareLoadedOnce = true
            }.onFailure { err ->
                if (reset) {
                    squareError = err.message ?: "加载歌单失败"
                }
            }

            squareLoading = false
            squareLoadingMore = false
        }
    }

    fun ensureToplistsLoaded() {
        if (toplistsLoaded) return
        loadToplists(force = false)
    }

    fun loadToplists(force: Boolean = true) {
        if (toplistsLoaded && !force) return
        if (toplistsLoading) return
        viewModelScope.launch {
            toplistsLoading = true
            toplistsError = null
            runCatching {
                container.ncmService.fetchToplists()
            }.onSuccess {
                toplists = it
                toplistsLoaded = true
            }.onFailure {
                toplistsError = it.message ?: "加载排行榜失败"
            }
            toplistsLoading = false
        }
    }

    fun handleBannerClick(
        banner: NCMBanner,
        onOpenPlaylist: (Long) -> Unit,
        onOpenAlbum: (Long) -> Unit
    ) {
        when (banner.targetType) {
            1 -> {
                if (banner.targetId > 0L) {
                    viewModelScope.launch {
                        val song = runCatching {
                            container.ncmService.fetchSongsByIds(listOf(banner.targetId)).firstOrNull()
                        }.getOrNull()
                        if (song != null) {
                            container.playerController.playSong(song)
                        }
                    }
                }
            }
            10 -> if (banner.targetId > 0L) onOpenAlbum(banner.targetId)
            1000 -> if (banner.targetId > 0L) onOpenPlaylist(banner.targetId)
            else -> {
                if (banner.targetId > 0L) {
                    onOpenPlaylist(banner.targetId)
                }
            }
        }
    }

    class Factory(private val container: AppContainer) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T {
            return DiscoverViewModel(container) as T
        }
    }
}
