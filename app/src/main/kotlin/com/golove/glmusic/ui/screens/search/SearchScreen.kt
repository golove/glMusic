package com.golove.glmusic.ui.screens.search

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.Clear
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.NorthEast
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.golove.glmusic.AppContainer
import com.golove.glmusic.model.AccountProfile
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.ui.components.ArtworkImage
import com.golove.glmusic.ui.components.BadgeTag
import com.golove.glmusic.ui.components.CapsuleTabBar
import com.golove.glmusic.ui.components.EmptyOrErrorCard
import com.golove.glmusic.ui.components.FloatingTopHeader
import com.golove.glmusic.ui.components.FrostedCard
import com.golove.glmusic.ui.components.SectionTitle
import com.golove.glmusic.ui.components.SongRowItem
import com.golove.glmusic.ui.theme.LocalGlThemePalette
import kotlinx.coroutines.launch

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SearchScreen(
    container: AppContainer,
    accountProfile: AccountProfile?,
    bottomPadding: Dp,
    onOpenThemePicker: () -> Unit,
    onOpenAccount: () -> Unit,
    onOpenPlaylist: (Long) -> Unit,
    onOpenAlbum: (Long) -> Unit,
    onOpenArtist: (Long) -> Unit,
    onAddToPlaylist: (NCMSong) -> Unit
) {
    val vm: SearchViewModel = viewModel(factory = SearchViewModel.Factory(container))
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val keyboard = LocalSoftwareKeyboardController.current
    val searchHistory by container.preferences.searchHistoryFlow.collectAsStateWithLifecycle(emptyList())

    Column(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding()
    ) {
        FloatingTopHeader(
            title = "搜索",
            palette = palette,
            accountProfile = accountProfile,
            onOpenThemePicker = onOpenThemePicker,
            onOpenAccount = onOpenAccount
        )

        // Frosted Search Bar
        FrostedCard(
            cornerRadius = 18.dp,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp)
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 11.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(
                    imageVector = Icons.Rounded.Search,
                    contentDescription = null,
                    tint = palette.accent,
                    modifier = Modifier.size(20.dp)
                )
                Spacer(modifier = Modifier.width(10.dp))
                Box(modifier = Modifier.weight(1f)) {
                    if (vm.queryText.isEmpty()) {
                        Text(
                            text = vm.defaultShowKeyword,
                            color = palette.textTertiary,
                            fontSize = 14.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    BasicTextField(
                        value = vm.queryText,
                        onValueChange = { vm.onQueryChanged(it) },
                        singleLine = true,
                        textStyle = TextStyle(
                            color = palette.textPrimary,
                            fontSize = 14.5.sp
                        ),
                        cursorBrush = SolidColor(palette.accent),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                        keyboardActions = KeyboardActions(
                            onSearch = {
                                keyboard?.hide()
                                vm.submitSearch()
                            }
                        ),
                        modifier = Modifier.fillMaxWidth()
                    )
                }
                if (vm.queryText.isNotEmpty()) {
                    Icon(
                        imageVector = Icons.Rounded.Clear,
                        contentDescription = "清空",
                        tint = palette.textTertiary,
                        modifier = Modifier
                            .size(19.dp)
                            .clickable { vm.clearInput() }
                    )
                    Spacer(modifier = Modifier.width(8.dp))
                }
                Text(
                    text = "搜索",
                    color = palette.accent,
                    fontSize = 13.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(RoundedCornerShape(8.dp))
                        .clickable {
                            keyboard?.hide()
                            vm.submitSearch()
                        }
                        .padding(horizontal = 4.dp, vertical = 2.dp)
                )
            }
        }

        when {
            vm.showSuggestions && vm.suggestions.isNotEmpty() -> {
                LazyColumn(
                    contentPadding = PaddingValues(
                        start = 16.dp,
                        end = 16.dp,
                        top = 8.dp,
                        bottom = bottomPadding + 20.dp
                    ),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                    modifier = Modifier.fillMaxSize()
                ) {
                    items(vm.suggestions, key = { "${it.keyword}-${it.category}" }) { item ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .clickable {
                                    keyboard?.hide()
                                    vm.submitSearch(item.keyword)
                                }
                                .padding(horizontal = 12.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Search,
                                contentDescription = null,
                                tint = palette.textTertiary,
                                modifier = Modifier.size(17.dp)
                            )
                            Text(
                                text = item.keyword,
                                color = palette.textPrimary,
                                fontSize = 14.5.sp,
                                modifier = Modifier.weight(1f)
                            )
                            BadgeTag(
                                text = item.category,
                                background = palette.chipBackground,
                                contentColor = palette.textSecondary
                            )
                        }
                    }
                }
            }

            vm.submittedQuery.isNotEmpty() -> {
                SearchResultsView(
                    vm = vm,
                    container = container,
                    bottomPadding = bottomPadding,
                    onOpenPlaylist = onOpenPlaylist,
                    onOpenAlbum = onOpenAlbum,
                    onOpenArtist = onOpenArtist,
                    onAddToPlaylist = onAddToPlaylist
                )
            }

            else -> {
                // Idle view: History + Hot Search
                LazyColumn(
                    contentPadding = PaddingValues(
                        start = 16.dp,
                        end = 16.dp,
                        top = 12.dp,
                        bottom = bottomPadding + 20.dp
                    ),
                    verticalArrangement = Arrangement.spacedBy(18.dp),
                    modifier = Modifier.fillMaxSize()
                ) {
                    if (searchHistory.isNotEmpty()) {
                        item(key = "history") {
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    SectionTitle(title = "搜索历史", modifier = Modifier.weight(1f))
                                    Row(
                                        modifier = Modifier
                                            .clip(CircleShape)
                                            .clickable { vm.clearHistory() }
                                            .padding(horizontal = 8.dp, vertical = 4.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(3.dp)
                                    ) {
                                        Icon(
                                            imageVector = Icons.Rounded.DeleteOutline,
                                            contentDescription = "清空历史",
                                            tint = palette.textTertiary,
                                            modifier = Modifier.size(15.dp)
                                        )
                                        Text(
                                            text = "清空",
                                            color = palette.textTertiary,
                                            fontSize = 12.sp
                                        )
                                    }
                                }
                                FlowRow(
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    searchHistory.forEach { term ->
                                        Row(
                                            modifier = Modifier
                                                .clip(CircleShape)
                                                .background(palette.surfaceFrosted)
                                                .clickable {
                                                    keyboard?.hide()
                                                    vm.submitSearch(term)
                                                }
                                                .padding(start = 12.dp, end = 8.dp, top = 6.dp, bottom = 6.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(5.dp)
                                        ) {
                                            Text(
                                                text = term,
                                                color = palette.textPrimary,
                                                fontSize = 12.5.sp,
                                                maxLines = 1
                                            )
                                            Icon(
                                                imageVector = Icons.Rounded.Close,
                                                contentDescription = "删除",
                                                tint = palette.textTertiary,
                                                modifier = Modifier
                                                    .size(14.dp)
                                                    .clickable { vm.removeHistory(term) }
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if (vm.hotSearches.isNotEmpty()) {
                        item(key = "hotHeader") {
                            SectionTitle(title = "热搜榜", subtitle = "实时热词")
                        }
                        item(key = "hotCard") {
                            FrostedCard(cornerRadius = 20.dp) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = 8.dp, horizontal = 6.dp)
                                ) {
                                    vm.hotSearches.forEach { hot ->
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .clip(RoundedCornerShape(12.dp))
                                                .clickable {
                                                    keyboard?.hide()
                                                    vm.submitSearch(hot.searchWord)
                                                }
                                                .padding(horizontal = 12.dp, vertical = 10.dp),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            Text(
                                                text = hot.rank.toString(),
                                                color = if (hot.rank <= 3) palette.accent else palette.textTertiary,
                                                fontSize = 15.sp,
                                                fontWeight = FontWeight.Bold,
                                                modifier = Modifier.width(28.dp)
                                            )
                                            Column(modifier = Modifier.weight(1f)) {
                                                Row(
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                                ) {
                                                    Text(
                                                        text = hot.searchWord,
                                                        color = palette.textPrimary,
                                                        fontSize = 14.5.sp,
                                                        fontWeight = if (hot.rank <= 3) FontWeight.SemiBold else FontWeight.Medium
                                                    )
                                                    if (hot.isHot) {
                                                        BadgeTag(
                                                            text = "HOT",
                                                            background = Color(0xFFFA2D48).copy(alpha = 0.16f),
                                                            contentColor = Color(0xFFE03E47)
                                                        )
                                                    } else if (hot.isUp) {
                                                        BadgeTag(
                                                            text = "UP",
                                                            background = palette.accentSoft,
                                                            contentColor = palette.accent
                                                        )
                                                    }
                                                }
                                                if (hot.content.isNotBlank()) {
                                                    Text(
                                                        text = hot.content,
                                                        color = palette.textSecondary,
                                                        fontSize = 11.5.sp,
                                                        maxLines = 1,
                                                        overflow = TextOverflow.Ellipsis
                                                    )
                                                }
                                            }
                                            Icon(
                                                imageVector = Icons.Rounded.NorthEast,
                                                contentDescription = null,
                                                tint = palette.textTertiary,
                                                modifier = Modifier.size(16.dp)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SearchResultsView(
    vm: SearchViewModel,
    container: AppContainer,
    bottomPadding: Dp,
    onOpenPlaylist: (Long) -> Unit,
    onOpenAlbum: (Long) -> Unit,
    onOpenArtist: (Long) -> Unit,
    onAddToPlaylist: (NCMSong) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val scopes = remember { listOf("单曲", "歌单", "专辑", "歌手") }
    val pagerState = rememberPagerState(initialPage = 0, pageCount = { scopes.size })

    val playerState by container.playerController.uiState.collectAsStateWithLifecycle()
    val favoriteIds by container.libraryRepository.favoriteSongIdsFlow.collectAsStateWithLifecycle(emptySet())
    val downloadedIds by container.libraryRepository.downloadedSongIds.collectAsStateWithLifecycle()
    val downloadingIds by container.libraryRepository.downloadingIds.collectAsStateWithLifecycle()

    Column(modifier = Modifier.fillMaxSize()) {
        CapsuleTabBar(
            tabs = scopes,
            selectedIndex = pagerState.currentPage,
            onSelect = { idx -> scope.launch { pagerState.animateScrollToPage(idx) } },
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
        )

        when {
            vm.isSearching -> {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = palette.accent)
                }
            }
            vm.searchError != null -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(20.dp),
                    contentAlignment = Alignment.Center
                ) {
                    EmptyOrErrorCard(
                        message = vm.searchError.orEmpty(),
                        actionLabel = "重试",
                        onAction = { vm.submitSearch(vm.submittedQuery) }
                    )
                }
            }
            else -> {
                HorizontalPager(
                    state = pagerState,
                    modifier = Modifier.weight(1f)
                ) { page ->
                    when (page) {
                        0 -> {
                            if (vm.songResults.isEmpty()) {
                                Box(
                                    modifier = Modifier.fillMaxSize().padding(20.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    EmptyOrErrorCard(message = "未找到相关单曲")
                                }
                            } else {
                                LazyColumn(
                                    contentPadding = PaddingValues(
                                        start = 16.dp,
                                        end = 16.dp,
                                        top = 4.dp,
                                        bottom = bottomPadding + 20.dp
                                    ),
                                    verticalArrangement = Arrangement.spacedBy(4.dp),
                                    modifier = Modifier.fillMaxSize()
                                ) {
                                    itemsIndexed(
                                        items = vm.songResults,
                                        key = { idx, song -> "s-${song.id}-$idx" }
                                    ) { idx, song ->
                                        SongRowItem(
                                            song = song,
                                            isPlaying = playerState.currentSong?.id == song.id,
                                            isFavorite = favoriteIds.contains(song.id),
                                            isDownloaded = downloadedIds.contains(song.onlineSongId ?: song.id),
                                            isDownloading = downloadingIds.contains(song.onlineSongId ?: song.id),
                                            indexNumber = idx + 1,
                                            onClick = { container.playerController.playSong(song, queue = vm.songResults) },
                                            onToggleFavorite = {
                                                scope.launch { container.libraryRepository.toggleFavorite(song) }
                                            },
                                            onAddToPlaylist = { onAddToPlaylist(song) },
                                            onDownload = { container.libraryRepository.downloadSong(song) },
                                            onDeleteDownload = {
                                                scope.launch {
                                                    container.libraryRepository.deleteDownloadedSong(song.onlineSongId ?: song.id)
                                                }
                                            },
                                            onGoToArtist = song.primaryArtistId?.let { aid -> { onOpenArtist(aid) } },
                                            onGoToAlbum = if (song.albumId > 0L) {
                                                { onOpenAlbum(song.albumId) }
                                            } else null
                                        )
                                    }
                                    if (vm.songHasMore) {
                                        item(key = "moreSongs") {
                                            LoadMoreFooter(
                                                loading = vm.songLoadingMore,
                                                onClick = { vm.loadMoreSongs() }
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        1 -> {
                            if (vm.playlistResults.isEmpty()) {
                                Box(
                                    modifier = Modifier.fillMaxSize().padding(20.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    EmptyOrErrorCard(message = "未找到相关歌单")
                                }
                            } else {
                                LazyColumn(
                                    contentPadding = PaddingValues(
                                        start = 16.dp,
                                        end = 16.dp,
                                        top = 4.dp,
                                        bottom = bottomPadding + 20.dp
                                    ),
                                    verticalArrangement = Arrangement.spacedBy(10.dp),
                                    modifier = Modifier.fillMaxSize()
                                ) {
                                    items(vm.playlistResults, key = { "sp-${it.id}" }) { pl ->
                                        FrostedCard(
                                            cornerRadius = 16.dp,
                                            onClick = { onOpenPlaylist(pl.id) }
                                        ) {
                                            Row(
                                                modifier = Modifier
                                                    .fillMaxWidth()
                                                    .padding(10.dp),
                                                verticalAlignment = Alignment.CenterVertically,
                                                horizontalArrangement = Arrangement.spacedBy(12.dp)
                                            ) {
                                                ArtworkImage(
                                                    url = pl.coverUrl,
                                                    contentDescription = pl.name,
                                                    modifier = Modifier.size(54.dp),
                                                    cornerRadius = 12.dp
                                                )
                                                Column(modifier = Modifier.weight(1f)) {
                                                    Text(
                                                        text = pl.name,
                                                        color = palette.textPrimary,
                                                        fontSize = 14.5.sp,
                                                        fontWeight = FontWeight.SemiBold,
                                                        maxLines = 1,
                                                        overflow = TextOverflow.Ellipsis
                                                    )
                                                    val meta = buildList {
                                                        if (pl.trackCount > 0) add("${pl.trackCount} 首")
                                                        pl.creatorName?.takeIf { it.isNotBlank() }?.let { add("by $it") }
                                                    }.joinToString(" · ")
                                                    if (meta.isNotEmpty()) {
                                                        Text(
                                                            text = meta,
                                                            color = palette.textSecondary,
                                                            fontSize = 12.sp,
                                                            maxLines = 1,
                                                            overflow = TextOverflow.Ellipsis
                                                        )
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    if (vm.playlistHasMore) {
                                        item(key = "morePl") {
                                            LoadMoreFooter(
                                                loading = vm.playlistLoadingMore,
                                                onClick = { vm.loadMorePlaylists() }
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        2 -> {
                            if (vm.albumResults.isEmpty()) {
                                Box(
                                    modifier = Modifier.fillMaxSize().padding(20.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    EmptyOrErrorCard(message = "未找到相关专辑", icon = Icons.Rounded.Album)
                                }
                            } else {
                                LazyColumn(
                                    contentPadding = PaddingValues(
                                        start = 16.dp,
                                        end = 16.dp,
                                        top = 4.dp,
                                        bottom = bottomPadding + 20.dp
                                    ),
                                    verticalArrangement = Arrangement.spacedBy(10.dp),
                                    modifier = Modifier.fillMaxSize()
                                ) {
                                    items(vm.albumResults, key = { "sa-${it.id}" }) { alb ->
                                        FrostedCard(
                                            cornerRadius = 16.dp,
                                            onClick = { onOpenAlbum(alb.id) }
                                        ) {
                                            Row(
                                                modifier = Modifier
                                                    .fillMaxWidth()
                                                    .padding(10.dp),
                                                verticalAlignment = Alignment.CenterVertically,
                                                horizontalArrangement = Arrangement.spacedBy(12.dp)
                                            ) {
                                                ArtworkImage(
                                                    url = alb.coverUrl,
                                                    contentDescription = alb.name,
                                                    modifier = Modifier.size(54.dp),
                                                    cornerRadius = 12.dp,
                                                    placeholderIcon = Icons.Rounded.Album
                                                )
                                                Column(modifier = Modifier.weight(1f)) {
                                                    Text(
                                                        text = alb.name,
                                                        color = palette.textPrimary,
                                                        fontSize = 14.5.sp,
                                                        fontWeight = FontWeight.SemiBold,
                                                        maxLines = 1,
                                                        overflow = TextOverflow.Ellipsis
                                                    )
                                                    val meta = buildList {
                                                        if (alb.artistName.isNotBlank()) add(alb.artistName)
                                                        if (alb.publishDateText.isNotBlank()) add(alb.publishDateText)
                                                    }.joinToString(" · ")
                                                    if (meta.isNotEmpty()) {
                                                        Text(
                                                            text = meta,
                                                            color = palette.textSecondary,
                                                            fontSize = 12.sp,
                                                            maxLines = 1,
                                                            overflow = TextOverflow.Ellipsis
                                                        )
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    if (vm.albumHasMore) {
                                        item(key = "moreAlb") {
                                            LoadMoreFooter(
                                                loading = vm.albumLoadingMore,
                                                onClick = { vm.loadMoreAlbums() }
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        3 -> {
                            if (vm.artistResults.isEmpty()) {
                                Box(
                                    modifier = Modifier.fillMaxSize().padding(20.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    EmptyOrErrorCard(message = "未找到相关歌手", icon = Icons.Rounded.Person)
                                }
                            } else {
                                LazyColumn(
                                    contentPadding = PaddingValues(
                                        start = 16.dp,
                                        end = 16.dp,
                                        top = 4.dp,
                                        bottom = bottomPadding + 20.dp
                                    ),
                                    verticalArrangement = Arrangement.spacedBy(10.dp),
                                    modifier = Modifier.fillMaxSize()
                                ) {
                                    items(vm.artistResults, key = { "sr-${it.id}" }) { art ->
                                        FrostedCard(
                                            cornerRadius = 16.dp,
                                            onClick = { onOpenArtist(art.id) }
                                        ) {
                                            Row(
                                                modifier = Modifier
                                                    .fillMaxWidth()
                                                    .padding(10.dp),
                                                verticalAlignment = Alignment.CenterVertically,
                                                horizontalArrangement = Arrangement.spacedBy(12.dp)
                                            ) {
                                                ArtworkImage(
                                                    url = art.avatarUrl,
                                                    contentDescription = art.name,
                                                    modifier = Modifier.size(54.dp),
                                                    cornerRadius = 27.dp,
                                                    placeholderIcon = Icons.Rounded.Person
                                                )
                                                Column(modifier = Modifier.weight(1f)) {
                                                    Text(
                                                        text = art.name,
                                                        color = palette.textPrimary,
                                                        fontSize = 15.sp,
                                                        fontWeight = FontWeight.SemiBold,
                                                        maxLines = 1,
                                                        overflow = TextOverflow.Ellipsis
                                                    )
                                                    if (art.aliasText.isNotBlank()) {
                                                        Text(
                                                            text = art.aliasText,
                                                            color = palette.textSecondary,
                                                            fontSize = 12.sp,
                                                            maxLines = 1,
                                                            overflow = TextOverflow.Ellipsis
                                                        )
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    if (vm.artistHasMore) {
                                        item(key = "moreArt") {
                                            LoadMoreFooter(
                                                loading = vm.artistLoadingMore,
                                                onClick = { vm.loadMoreArtists() }
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LoadMoreFooter(
    loading: Boolean,
    onClick: () -> Unit
) {
    val palette = LocalGlThemePalette.current
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 10.dp),
        contentAlignment = Alignment.Center
    ) {
        if (loading) {
            CircularProgressIndicator(
                modifier = Modifier.size(22.dp),
                color = palette.accent,
                strokeWidth = 2.dp
            )
        } else {
            Button(
                onClick = onClick,
                shape = CircleShape,
                colors = ButtonDefaults.buttonColors(
                    containerColor = palette.surfaceFrostedStrong,
                    contentColor = palette.textPrimary
                )
            ) {
                Text("加载更多", fontSize = 13.sp)
            }
        }
    }
}
