package com.golove.glmusic.ui.screens.search

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import com.golove.glmusic.AppContainer
import com.golove.glmusic.model.HotSearchItem
import com.golove.glmusic.model.NCMAlbum
import com.golove.glmusic.model.NCMArtist
import com.golove.glmusic.model.NCMPlaylist
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.model.SearchSuggestItem
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

class SearchViewModel(
    private val container: AppContainer
) : ViewModel() {

    var queryText by mutableStateOf("")
        private set
    var submittedQuery by mutableStateOf("")
        private set
    var defaultShowKeyword by mutableStateOf("搜索歌曲、歌手、歌单、专辑")
        private set
    var defaultRealKeyword by mutableStateOf("")
        private set

    var hotSearches by mutableStateOf<List<HotSearchItem>>(emptyList())
        private set
    var suggestions by mutableStateOf<List<SearchSuggestItem>>(emptyList())
        private set
    var showSuggestions by mutableStateOf(false)
        private set

    var isSearching by mutableStateOf(false)
        private set
    var searchError by mutableStateOf<String?>(null)
        private set

    var songResults by mutableStateOf<List<NCMSong>>(emptyList())
        private set
    var songHasMore by mutableStateOf(false)
        private set
    var songLoadingMore by mutableStateOf(false)
        private set

    var playlistResults by mutableStateOf<List<NCMPlaylist>>(emptyList())
        private set
    var playlistHasMore by mutableStateOf(false)
        private set
    var playlistLoadingMore by mutableStateOf(false)
        private set

    var albumResults by mutableStateOf<List<NCMAlbum>>(emptyList())
        private set
    var albumHasMore by mutableStateOf(false)
        private set
    var albumLoadingMore by mutableStateOf(false)
        private set

    var artistResults by mutableStateOf<List<NCMArtist>>(emptyList())
        private set
    var artistHasMore by mutableStateOf(false)
        private set
    var artistLoadingMore by mutableStateOf(false)
        private set

    private var suggestJob: Job? = null
    private var searchJob: Job? = null

    init {
        loadDiscoveryHints()
    }

    fun loadDiscoveryHints() {
        viewModelScope.launch {
            runCatching { container.ncmService.fetchDefaultSearchKeyword() }
                .onSuccess { (show, real) ->
                    if (show.isNotBlank()) defaultShowKeyword = show
                    if (real.isNotBlank()) defaultRealKeyword = real
                }
            runCatching { container.ncmService.fetchHotSearch() }
                .onSuccess { hotSearches = it }
        }
    }

    fun onQueryChanged(newQuery: String) {
        queryText = newQuery
        suggestJob?.cancel()
        val trimmed = newQuery.trim()
        if (trimmed.isEmpty()) {
            suggestions = emptyList()
            showSuggestions = false
            submittedQuery = ""
            return
        }
        showSuggestions = true
        suggestJob = viewModelScope.launch {
            delay(280L)
            runCatching {
                container.ncmService.fetchSearchSuggest(trimmed)
            }.onSuccess {
                if (queryText.trim() == trimmed) {
                    suggestions = it
                }
            }
        }
    }

    fun clearInput() {
        suggestJob?.cancel()
        searchJob?.cancel()
        queryText = ""
        submittedQuery = ""
        suggestions = emptyList()
        showSuggestions = false
        searchError = null
    }

    fun submitSearch(rawKeyword: String? = null) {
        val candidate = (rawKeyword ?: queryText).trim().ifEmpty { defaultRealKeyword.trim() }
        if (candidate.isEmpty()) return

        suggestJob?.cancel()
        queryText = candidate
        submittedQuery = candidate
        showSuggestions = false
        suggestions = emptyList()

        searchJob?.cancel()
        searchJob = viewModelScope.launch {
            container.preferences.addSearchHistory(candidate)
            isSearching = true
            searchError = null

            val sDef = async { runCatching { container.ncmService.searchSongs(candidate, 30, 0) } }
            val pDef = async { runCatching { container.ncmService.searchPlaylists(candidate, 30, 0) } }
            val aDef = async { runCatching { container.ncmService.searchAlbums(candidate, 30, 0) } }
            val rDef = async { runCatching { container.ncmService.searchArtists(candidate, 30, 0) } }

            val sRes = sDef.await()
            val pRes = pDef.await()
            val aRes = aDef.await()
            val rRes = rDef.await()

            sRes.getOrNull()?.let {
                songResults = it.items
                songHasMore = it.hasMore
            }
            pRes.getOrNull()?.let {
                playlistResults = it.items
                playlistHasMore = it.hasMore
            }
            aRes.getOrNull()?.let {
                albumResults = it.items
                albumHasMore = it.hasMore
            }
            rRes.getOrNull()?.let {
                artistResults = it.items
                artistHasMore = it.hasMore
            }

            if (sRes.isFailure && pRes.isFailure && aRes.isFailure && rRes.isFailure) {
                searchError = sRes.exceptionOrNull()?.message ?: "搜索失败，请检查网络连接"
            }

            isSearching = false
        }
    }

    fun loadMoreSongs() {
        val q = submittedQuery
        if (q.isBlank() || songLoadingMore || !songHasMore) return
        viewModelScope.launch {
            songLoadingMore = true
            runCatching {
                container.ncmService.searchSongs(q, limit = 30, offset = songResults.size)
            }.onSuccess { page ->
                songResults = (songResults + page.items).distinctBy { it.id }
                songHasMore = page.hasMore
            }
            songLoadingMore = false
        }
    }

    fun loadMorePlaylists() {
        val q = submittedQuery
        if (q.isBlank() || playlistLoadingMore || !playlistHasMore) return
        viewModelScope.launch {
            playlistLoadingMore = true
            runCatching {
                container.ncmService.searchPlaylists(q, limit = 30, offset = playlistResults.size)
            }.onSuccess { page ->
                playlistResults = (playlistResults + page.items).distinctBy { it.id }
                playlistHasMore = page.hasMore
            }
            playlistLoadingMore = false
        }
    }

    fun loadMoreAlbums() {
        val q = submittedQuery
        if (q.isBlank() || albumLoadingMore || !albumHasMore) return
        viewModelScope.launch {
            albumLoadingMore = true
            runCatching {
                container.ncmService.searchAlbums(q, limit = 30, offset = albumResults.size)
            }.onSuccess { page ->
                albumResults = (albumResults + page.items).distinctBy { it.id }
                albumHasMore = page.hasMore
            }
            albumLoadingMore = false
        }
    }

    fun loadMoreArtists() {
        val q = submittedQuery
        if (q.isBlank() || artistLoadingMore || !artistHasMore) return
        viewModelScope.launch {
            artistLoadingMore = true
            runCatching {
                container.ncmService.searchArtists(q, limit = 30, offset = artistResults.size)
            }.onSuccess { page ->
                artistResults = (artistResults + page.items).distinctBy { it.id }
                artistHasMore = page.hasMore
            }
            artistLoadingMore = false
        }
    }

    fun removeHistory(query: String) {
        viewModelScope.launch { container.preferences.removeSearchHistory(query) }
    }

    fun clearHistory() {
        viewModelScope.launch { container.preferences.clearSearchHistory() }
    }

    class Factory(private val container: AppContainer) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T {
            return SearchViewModel(container) as T
        }
    }
}
