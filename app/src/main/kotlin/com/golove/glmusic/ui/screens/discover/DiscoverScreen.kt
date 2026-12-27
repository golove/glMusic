package com.golove.glmusic.ui.screens.discover

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Apps
import androidx.compose.material.icons.rounded.Leaderboard
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.golove.glmusic.AppContainer
import com.golove.glmusic.model.AccountProfile
import com.golove.glmusic.model.NCMBanner
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.model.NCMToplist
import com.golove.glmusic.ui.components.AlbumGridCard
import com.golove.glmusic.ui.components.ArtworkImage
import com.golove.glmusic.ui.components.CapsuleTabBar
import com.golove.glmusic.ui.components.EmptyOrErrorCard
import com.golove.glmusic.ui.components.FloatingTopHeader
import com.golove.glmusic.ui.components.FrostedCard
import com.golove.glmusic.ui.components.PlaylistGridCard
import com.golove.glmusic.ui.components.SectionTitle
import com.golove.glmusic.ui.components.SongRowItem
import com.golove.glmusic.ui.theme.LocalGlThemePalette
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun DiscoverScreen(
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
    val vm: DiscoverViewModel = viewModel(factory = DiscoverViewModel.Factory(container))
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val tabs = remember { listOf("为你推荐", "新歌", "歌单", "排行榜") }
    val pagerState = rememberPagerState(initialPage = 0, pageCount = { tabs.size })

    LaunchedEffect(pagerState.currentPage) {
        when (pagerState.currentPage) {
            1 -> vm.ensureNewMusicLoaded()
            2 -> vm.ensurePlaylistsLoaded()
            3 -> vm.ensureToplistsLoaded()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding()
    ) {
        FloatingTopHeader(
            title = "让好音乐，发生。",
            palette = palette,
            accountProfile = accountProfile,
            onOpenThemePicker = onOpenThemePicker,
            onOpenAccount = onOpenAccount
        )

        CapsuleTabBar(
            tabs = tabs,
            selectedIndex = pagerState.currentPage,
            onSelect = { idx ->
                scope.launch { pagerState.animateScrollToPage(idx) }
            },
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp)
        )

        HorizontalPager(
            state = pagerState,
            modifier = Modifier.weight(1f)
        ) { page ->
            when (page) {
                0 -> RecommendTabPage(
                    vm = vm,
                    container = container,
                    bottomPadding = bottomPadding,
                    onOpenPlaylist = onOpenPlaylist,
                    onOpenAlbum = onOpenAlbum,
                    onOpenArtist = onOpenArtist,
                    onAddToPlaylist = onAddToPlaylist
                )
                1 -> NewMusicTabPage(
                    vm = vm,
                    container = container,
                    bottomPadding = bottomPadding,
                    onOpenAlbum = onOpenAlbum,
                    onOpenArtist = onOpenArtist,
                    onAddToPlaylist = onAddToPlaylist
                )
                2 -> PlaylistsTabPage(
                    vm = vm,
                    bottomPadding = bottomPadding,
                    onOpenPlaylist = onOpenPlaylist
                )
                3 -> ToplistsTabPage(
                    vm = vm,
                    bottomPadding = bottomPadding,
                    onOpenPlaylist = onOpenPlaylist
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun RecommendTabPage(
    vm: DiscoverViewModel,
    container: AppContainer,
    bottomPadding: Dp,
    onOpenPlaylist: (Long) -> Unit,
    onOpenAlbum: (Long) -> Unit,
    onOpenArtist: (Long) -> Unit,
    onAddToPlaylist: (NCMSong) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val playerState by container.playerController.uiState.collectAsStateWithLifecycle()
    val favoriteIds by container.libraryRepository.favoriteSongIdsFlow.collectAsStateWithLifecycle(emptySet())
    val downloadedIds by container.libraryRepository.downloadedSongIds.collectAsStateWithLifecycle()
    val downloadingIds by container.libraryRepository.downloadingIds.collectAsStateWithLifecycle()

    PullToRefreshBox(
        isRefreshing = vm.recommendRefreshing,
        onRefresh = { vm.loadRecommend(force = true, isRefresh = true) },
        modifier = Modifier.fillMaxSize()
    ) {
        when {
            vm.recommendLoading && vm.personalizedPlaylists.isEmpty() && vm.banners.isEmpty() -> {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = palette.accent)
                }
            }
            vm.recommendError != null && vm.personalizedPlaylists.isEmpty() -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(20.dp),
                    contentAlignment = Alignment.Center
                ) {
                    EmptyOrErrorCard(
                        message = vm.recommendError.orEmpty(),
                        actionLabel = "重试",
                        onAction = { vm.loadRecommend(force = true) }
                    )
                }
            }
            else -> {
                LazyColumn(
                    contentPadding = PaddingValues(
                        top = 10.dp,
                        bottom = bottomPadding + 20.dp
                    ),
                    verticalArrangement = Arrangement.spacedBy(20.dp),
                    modifier = Modifier.fillMaxSize()
                ) {
                    if (vm.banners.isNotEmpty()) {
                        item(key = "banners") {
                            BannerCarousel(
                                banners = vm.banners,
                                onBannerClick = { banner ->
                                    vm.handleBannerClick(
                                        banner = banner,
                                        onOpenPlaylist = onOpenPlaylist,
                                        onOpenAlbum = onOpenAlbum
                                    )
                                }
                            )
                        }
                    }

                    if (vm.personalizedPlaylists.isNotEmpty()) {
                        item(key = "personalizedPlaylists") {
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                SectionTitle(
                                    title = "推荐歌单",
                                    subtitle = "精选好歌",
                                    modifier = Modifier.padding(horizontal = 16.dp)
                                )
                                LazyRow(
                                    contentPadding = PaddingValues(horizontal = 16.dp),
                                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                                ) {
                                    items(vm.personalizedPlaylists, key = { it.id }) { pl ->
                                        PlaylistGridCard(
                                            playlist = pl,
                                            onClick = { onOpenPlaylist(pl.id) },
                                            modifier = Modifier.width(126.dp)
                                        )
                                    }
                                }
                            }
                        }
                    }

                    if (vm.personalizedNewSongs.isNotEmpty()) {
                        item(key = "personalizedNewSongs") {
                            val columns = remember(vm.personalizedNewSongs) {
                                vm.personalizedNewSongs.chunked(3)
                            }
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                SectionTitle(
                                    title = "推荐新歌",
                                    subtitle = "每日发现",
                                    modifier = Modifier.padding(horizontal = 16.dp)
                                )
                                LazyRow(
                                    contentPadding = PaddingValues(horizontal = 16.dp),
                                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                                ) {
                                    itemsIndexed(
                                        items = columns,
                                        key = { idx, col -> "new-col-$idx-${col.first().id}" }
                                    ) { _, col ->
                                        FrostedCard(
                                            cornerRadius = 20.dp,
                                            modifier = Modifier.width(310.dp)
                                        ) {
                                            Column(
                                                modifier = Modifier
                                                    .fillMaxWidth()
                                                    .padding(6.dp),
                                                verticalArrangement = Arrangement.spacedBy(2.dp)
                                            ) {
                                                col.forEach { song ->
                                                    SongRowItem(
                                                        song = song,
                                                        isPlaying = playerState.currentSong?.id == song.id,
                                                        isFavorite = favoriteIds.contains(song.id),
                                                        isDownloaded = downloadedIds.contains(song.onlineSongId ?: song.id),
                                                        isDownloading = downloadingIds.contains(song.onlineSongId ?: song.id),
                                                        onClick = {
                                                            container.playerController.playSong(
                                                                song,
                                                                queue = vm.personalizedNewSongs
                                                            )
                                                        },
                                                        onToggleFavorite = {
                                                            scope.launch {
                                                                container.libraryRepository.toggleFavorite(song)
                                                            }
                                                        },
                                                        onAddToPlaylist = { onAddToPlaylist(song) },
                                                        onDownload = {
                                                            container.libraryRepository.downloadSong(song)
                                                        },
                                                        onDeleteDownload = {
                                                            scope.launch {
                                                                container.libraryRepository.deleteDownloadedSong(
                                                                    song.onlineSongId ?: song.id
                                                                )
                                                            }
                                                        },
                                                        onGoToArtist = song.primaryArtistId?.let { aid ->
                                                            { onOpenArtist(aid) }
                                                        },
                                                        onGoToAlbum = if (song.albumId > 0L) {
                                                            { onOpenAlbum(song.albumId) }
                                                        } else null
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if (vm.newestAlbums.isNotEmpty()) {
                        item(key = "newestAlbums") {
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                SectionTitle(
                                    title = "最新专辑",
                                    subtitle = "新碟热推",
                                    modifier = Modifier.padding(horizontal = 16.dp)
                                )
                                LazyRow(
                                    contentPadding = PaddingValues(horizontal = 16.dp),
                                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                                ) {
                                    items(vm.newestAlbums, key = { it.id }) { alb ->
                                        AlbumGridCard(
                                            album = alb,
                                            onClick = { onOpenAlbum(alb.id) },
                                            modifier = Modifier.width(126.dp)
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

@Composable
private fun BannerCarousel(
    banners: List<NCMBanner>,
    onBannerClick: (NCMBanner) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val bannerPagerState = rememberPagerState(pageCount = { banners.size })

    LaunchedEffect(banners.size) {
        if (banners.size > 1) {
            while (true) {
                delay(4500L)
                val next = (bannerPagerState.currentPage + 1) % banners.size
                bannerPagerState.animateScrollToPage(next)
            }
        }
    }

    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        HorizontalPager(
            state = bannerPagerState,
            contentPadding = PaddingValues(horizontal = 16.dp),
            pageSpacing = 12.dp,
            modifier = Modifier.fillMaxWidth()
        ) { idx ->
            val banner = banners[idx]
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(2.45f)
                    .clip(RoundedCornerShape(18.dp))
                    .clickable { onBannerClick(banner) }
            ) {
                ArtworkImage(
                    url = banner.imageUrl,
                    contentDescription = banner.typeTitle,
                    modifier = Modifier.fillMaxSize(),
                    cornerRadius = 18.dp
                )
                if (banner.typeTitle.isNotBlank()) {
                    val badgeColor = when (banner.titleColor.lowercase()) {
                        "blue" -> Color(0xFF297DF5)
                        else -> palette.accent
                    }
                    Box(
                        modifier = Modifier
                            .align(Alignment.BottomEnd)
                            .padding(10.dp)
                            .clip(RoundedCornerShape(8.dp))
                            .background(badgeColor.copy(alpha = 0.9f))
                            .padding(horizontal = 8.dp, vertical = 3.dp)
                    ) {
                        Text(
                            text = banner.typeTitle,
                            color = Color.White,
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.Bold
                        )
                    }
                }
            }
        }

        if (banners.size > 1) {
            Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                banners.indices.forEach { idx ->
                    val selected = idx == bannerPagerState.currentPage
                    Box(
                        modifier = Modifier
                            .width(if (selected) 16.dp else 6.dp)
                            .height(5.dp)
                            .clip(CircleShape)
                            .background(
                                if (selected) palette.accent else palette.textTertiary.copy(alpha = 0.35f)
                            )
                    )
                }
            }
        }
    }
}

@Composable
private fun NewMusicTabPage(
    vm: DiscoverViewModel,
    container: AppContainer,
    bottomPadding: Dp,
    onOpenAlbum: (Long) -> Unit,
    onOpenArtist: (Long) -> Unit,
    onAddToPlaylist: (NCMSong) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val playerState by container.playerController.uiState.collectAsStateWithLifecycle()
    val favoriteIds by container.libraryRepository.favoriteSongIdsFlow.collectAsStateWithLifecycle(emptySet())
    val downloadedIds by container.libraryRepository.downloadedSongIds.collectAsStateWithLifecycle()
    val downloadingIds by container.libraryRepository.downloadingIds.collectAsStateWithLifecycle()

    Column(modifier = Modifier.fillMaxSize()) {
        // Sub-mode toggle + Area chips
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            listOf("新歌速递", "新碟上架").forEachIndexed { idx, label ->
                val selected = vm.newMusicMode == idx
                Box(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(
                            if (selected) palette.accent else palette.surfaceFrosted
                        )
                        .clickable { vm.setNewMusicSubMode(idx) }
                        .padding(horizontal = 14.dp, vertical = 7.dp)
                ) {
                    Text(
                        text = label,
                        color = if (selected) Color.White else palette.textPrimary,
                        fontSize = 13.sp,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                    )
                }
            }
        }

        LazyRow(
            contentPadding = PaddingValues(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.padding(bottom = 8.dp)
        ) {
            itemsIndexed(vm.areaOptions) { idx, option ->
                val selected = idx == vm.selectedAreaIndex
                Box(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(
                            if (selected) palette.accentSoft else palette.chipBackground
                        )
                        .clickable { vm.selectArea(idx) }
                        .padding(horizontal = 14.dp, vertical = 6.dp)
                ) {
                    Text(
                        text = option.title,
                        color = if (selected) palette.accent else palette.textSecondary,
                        fontSize = 12.5.sp,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                    )
                }
            }
        }

        when {
            vm.newMusicLoading -> {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = palette.accent)
                }
            }
            vm.newMusicError != null -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(20.dp),
                    contentAlignment = Alignment.Center
                ) {
                    EmptyOrErrorCard(
                        message = vm.newMusicError.orEmpty(),
                        actionLabel = "重试",
                        onAction = { vm.loadNewMusic(force = true) }
                    )
                }
            }
            vm.newMusicMode == 0 -> {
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
                        items = vm.topSongs,
                        key = { idx, s -> "top-${s.id}-$idx" }
                    ) { idx, song ->
                        SongRowItem(
                            song = song,
                            isPlaying = playerState.currentSong?.id == song.id,
                            isFavorite = favoriteIds.contains(song.id),
                            isDownloaded = downloadedIds.contains(song.onlineSongId ?: song.id),
                            isDownloading = downloadingIds.contains(song.onlineSongId ?: song.id),
                            indexNumber = idx + 1,
                            onClick = { container.playerController.playSong(song, queue = vm.topSongs) },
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
                }
            }
            else -> {
                val rows = remember(vm.areaAlbums) { vm.areaAlbums.chunked(2) }
                LazyColumn(
                    contentPadding = PaddingValues(
                        start = 16.dp,
                        end = 16.dp,
                        top = 4.dp,
                        bottom = bottomPadding + 20.dp
                    ),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                    modifier = Modifier.fillMaxSize()
                ) {
                    itemsIndexed(
                        items = rows,
                        key = { idx, row -> "new-alb-$idx-${row.first().id}" }
                    ) { _, row ->
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            row.forEach { album ->
                                AlbumGridCard(
                                    album = album,
                                    onClick = { onOpenAlbum(album.id) },
                                    modifier = Modifier.weight(1f)
                                )
                            }
                            if (row.size == 1) {
                                Spacer(modifier = Modifier.weight(1f))
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PlaylistsTabPage(
    vm: DiscoverViewModel,
    bottomPadding: Dp,
    onOpenPlaylist: (Long) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val listState = rememberLazyListState()
    var showCategoriesSheet by remember { mutableStateOf(false) }

    val tagNames = remember(vm.hotTags, vm.selectedCategory) {
        val base = listOf("全部") + vm.hotTags.map { it.name }.filterNot { it == "全部" }
        if (vm.selectedCategory !in base) listOf("全部", vm.selectedCategory) + base.drop(1) else base
    }

    val shouldLoadMore by remember {
        derivedStateOf {
            val lastVisible = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            val total = listState.layoutInfo.totalItemsCount
            total > 0 && lastVisible >= total - 4
        }
    }

    LaunchedEffect(shouldLoadMore, vm.squareHasMore, vm.squarePlaylists.size) {
        if (shouldLoadMore && vm.squareHasMore && !vm.squareLoading && !vm.squareLoadingMore) {
            vm.loadPlaylists(reset = false)
        }
    }

    Column(modifier = Modifier.fillMaxSize()) {
        // Category chips row
        LazyRow(
            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (vm.categoryGroups.isNotEmpty()) {
                item(key = "allCatsBtn") {
                    Row(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(palette.surfaceFrostedStrong)
                            .clickable { showCategoriesSheet = true }
                            .padding(horizontal = 11.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Apps,
                            contentDescription = "全部分类",
                            tint = palette.accent,
                            modifier = Modifier.size(15.dp)
                        )
                        Text(
                            text = "分类",
                            color = palette.textPrimary,
                            fontSize = 12.5.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                }
            }

            items(tagNames, key = { it }) { tag ->
                val selected = tag == vm.selectedCategory
                Box(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(if (selected) palette.accent else palette.chipBackground)
                        .clickable { vm.selectPlaylistCategory(tag) }
                        .padding(horizontal = 13.dp, vertical = 6.dp)
                ) {
                    Text(
                        text = tag,
                        color = if (selected) Color.White else palette.textSecondary,
                        fontSize = 12.5.sp,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                    )
                }
            }
        }

        // Sort pills
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .padding(bottom = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            PlaylistSortMode.entries.forEach { mode ->
                val selected = mode == vm.selectedSortMode
                Box(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(if (selected) palette.accentSoft else Color.Transparent)
                        .clickable { vm.selectPlaylistSort(mode) }
                        .padding(horizontal = 12.dp, vertical = 5.dp)
                ) {
                    Text(
                        text = mode.label,
                        color = if (selected) palette.accent else palette.textSecondary,
                        fontSize = 12.5.sp,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                    )
                }
            }
        }

        when {
            vm.squareLoading && vm.squarePlaylists.isEmpty() -> {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = palette.accent)
                }
            }
            vm.squareError != null && vm.squarePlaylists.isEmpty() -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(20.dp),
                    contentAlignment = Alignment.Center
                ) {
                    EmptyOrErrorCard(
                        message = vm.squareError.orEmpty(),
                        actionLabel = "重试",
                        onAction = { vm.loadPlaylists(reset = true) }
                    )
                }
            }
            else -> {
                val rows = remember(vm.squarePlaylists) { vm.squarePlaylists.chunked(2) }
                LazyColumn(
                    state = listState,
                    contentPadding = PaddingValues(
                        start = 16.dp,
                        end = 16.dp,
                        top = 4.dp,
                        bottom = bottomPadding + 20.dp
                    ),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                    modifier = Modifier.fillMaxSize()
                ) {
                    itemsIndexed(
                        items = rows,
                        key = { idx, row -> "pl-row-$idx-${row.first().id}" }
                    ) { _, row ->
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            row.forEach { pl ->
                                PlaylistGridCard(
                                    playlist = pl,
                                    onClick = { onOpenPlaylist(pl.id) },
                                    modifier = Modifier.weight(1f)
                                )
                            }
                            if (row.size == 1) {
                                Spacer(modifier = Modifier.weight(1f))
                            }
                        }
                    }

                    if (vm.squareLoadingMore) {
                        item(key = "plLoadingMore") {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 12.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(22.dp),
                                    color = palette.accent,
                                    strokeWidth = 2.dp
                                )
                            }
                        }
                    } else if (vm.squareHasMore) {
                        item(key = "plLoadMoreBtn") {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 8.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Button(
                                    onClick = { vm.loadPlaylists(reset = false) },
                                    shape = CircleShape,
                                    colors = ButtonDefaults.buttonColors(
                                        containerColor = palette.surfaceFrostedStrong,
                                        contentColor = palette.textPrimary
                                    )
                                ) {
                                    Text("加载更多歌单", fontSize = 13.sp)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showCategoriesSheet) {
        val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ModalBottomSheet(
            onDismissRequest = { showCategoriesSheet = false },
            sheetState = sheetState,
            containerColor = palette.modalBackground,
            contentColor = palette.textPrimary
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .navigationBarsPadding()
                    .padding(horizontal = 20.dp)
                    .padding(bottom = 24.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Text(
                    text = "全部分类",
                    color = palette.textPrimary,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold
                )
                vm.categoryGroups.forEach { group ->
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            text = group.title,
                            color = palette.textSecondary,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                        val tagRows = group.tags.chunked(4)
                        tagRows.forEach { row ->
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                row.forEach { tag ->
                                    val selected = tag.name == vm.selectedCategory
                                    Box(
                                        modifier = Modifier
                                            .weight(1f)
                                            .clip(RoundedCornerShape(10.dp))
                                            .background(if (selected) palette.accent else palette.chipBackground)
                                            .clickable {
                                                vm.selectPlaylistCategory(tag.name)
                                                showCategoriesSheet = false
                                            }
                                            .padding(vertical = 8.dp, horizontal = 4.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            text = tag.name,
                                            color = if (selected) Color.White else palette.textPrimary,
                                            fontSize = 12.sp,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                }
                                repeat(4 - row.size) {
                                    Spacer(modifier = Modifier.weight(1f))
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
private fun ToplistsTabPage(
    vm: DiscoverViewModel,
    bottomPadding: Dp,
    onOpenPlaylist: (Long) -> Unit
) {
    val palette = LocalGlThemePalette.current

    when {
        vm.toplistsLoading && vm.toplists.isEmpty() -> {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = palette.accent)
            }
        }
        vm.toplistsError != null && vm.toplists.isEmpty() -> {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(20.dp),
                contentAlignment = Alignment.Center
            ) {
                EmptyOrErrorCard(
                    message = vm.toplistsError.orEmpty(),
                    icon = Icons.Rounded.Leaderboard,
                    actionLabel = "重试",
                    onAction = { vm.loadToplists(force = true) }
                )
            }
        }
        else -> {
            val official = remember(vm.toplists) {
                vm.toplists.filter { it.previewTracks.isNotEmpty() }
            }
            val global = remember(vm.toplists) {
                vm.toplists.filter { it.previewTracks.isEmpty() }
            }

            LazyColumn(
                contentPadding = PaddingValues(
                    start = 16.dp,
                    end = 16.dp,
                    top = 10.dp,
                    bottom = bottomPadding + 20.dp
                ),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                if (official.isNotEmpty()) {
                    item(key = "officialTitle") {
                        SectionTitle(title = "官方榜", subtitle = "实时热度")
                    }
                    items(official, key = { "off-${it.id}" }) { toplist ->
                        OfficialToplistCard(
                            toplist = toplist,
                            onClick = { onOpenPlaylist(toplist.id) }
                        )
                    }
                }

                if (global.isNotEmpty()) {
                    item(key = "globalTitle") {
                        Spacer(modifier = Modifier.height(6.dp))
                        SectionTitle(title = "精选与全球榜")
                    }
                    val rows = global.chunked(3)
                    itemsIndexed(
                        items = rows,
                        key = { idx, row -> "glob-$idx-${row.first().id}" }
                    ) { _, row ->
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            row.forEach { item ->
                                Column(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clip(RoundedCornerShape(14.dp))
                                        .clickable { onOpenPlaylist(item.id) }
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .aspectRatio(1f)
                                    ) {
                                        ArtworkImage(
                                            url = item.coverUrl,
                                            contentDescription = item.name,
                                            modifier = Modifier.fillMaxSize(),
                                            cornerRadius = 14.dp
                                        )
                                        if (!item.updateFrequency.isNullOrBlank()) {
                                            Box(
                                                modifier = Modifier
                                                    .align(Alignment.BottomStart)
                                                    .padding(6.dp)
                                                    .clip(RoundedCornerShape(6.dp))
                                                    .background(Color.Black.copy(alpha = 0.55f))
                                                    .padding(horizontal = 5.dp, vertical = 2.dp)
                                            ) {
                                                Text(
                                                    text = item.updateFrequency,
                                                    color = Color.White,
                                                    fontSize = 9.5.sp,
                                                    maxLines = 1
                                                )
                                            }
                                        }
                                    }
                                    Spacer(modifier = Modifier.height(5.dp))
                                    Text(
                                        text = item.name,
                                        color = palette.textPrimary,
                                        fontSize = 12.5.sp,
                                        fontWeight = FontWeight.Medium,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                            }
                            repeat(3 - row.size) {
                                Spacer(modifier = Modifier.weight(1f))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun OfficialToplistCard(
    toplist: NCMToplist,
    onClick: () -> Unit
) {
    val palette = LocalGlThemePalette.current
    FrostedCard(
        cornerRadius = 18.dp,
        onClick = onClick
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Box(modifier = Modifier.size(86.dp)) {
                ArtworkImage(
                    url = toplist.coverUrl,
                    contentDescription = toplist.name,
                    modifier = Modifier.fillMaxSize(),
                    cornerRadius = 14.dp
                )
                if (!toplist.updateFrequency.isNullOrBlank()) {
                    Box(
                        modifier = Modifier
                            .align(Alignment.BottomCenter)
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(bottomStart = 14.dp, bottomEnd = 14.dp))
                            .background(
                                Brush.verticalGradient(
                                    listOf(Color.Transparent, Color.Black.copy(alpha = 0.65f))
                                )
                            )
                            .padding(vertical = 3.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = toplist.updateFrequency,
                            color = Color.White,
                            fontSize = 9.5.sp,
                            maxLines = 1
                        )
                    }
                }
            }

            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                Text(
                    text = toplist.name,
                    color = palette.textPrimary,
                    fontSize = 15.5.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                toplist.previewTracks.take(3).forEachIndexed { idx, (songName, artistName) ->
                    Text(
                        text = "${idx + 1}. $songName - $artistName",
                        color = palette.textSecondary,
                        fontSize = 12.5.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
    }
}
