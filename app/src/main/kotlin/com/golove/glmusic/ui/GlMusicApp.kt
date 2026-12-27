package com.golove.glmusic.ui

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Explore
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.golove.glmusic.AppContainer
import com.golove.glmusic.data.prefs.AppPreferences
import com.golove.glmusic.model.NCMPlaylist
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.ui.components.AppPageBackground
import com.golove.glmusic.ui.components.FrostedCard
import com.golove.glmusic.ui.screens.detail.AlbumDetailScreen
import com.golove.glmusic.ui.screens.detail.ArtistDetailScreen
import com.golove.glmusic.ui.screens.detail.CustomPlaylistDetailScreen
import com.golove.glmusic.ui.screens.detail.PlaylistDetailScreen
import com.golove.glmusic.ui.screens.discover.DiscoverScreen
import com.golove.glmusic.ui.screens.library.LibraryScreen
import com.golove.glmusic.ui.screens.player.AddToPlaylistSheet
import com.golove.glmusic.ui.screens.player.MiniPlayerBar
import com.golove.glmusic.ui.screens.player.NowPlayingSheet
import com.golove.glmusic.ui.screens.player.QueueSheet
import com.golove.glmusic.ui.screens.search.SearchScreen
import com.golove.glmusic.ui.screens.settings.AccountAndUnblockSheet
import com.golove.glmusic.ui.screens.settings.ThemePickerSheet
import com.golove.glmusic.ui.theme.GlMusicTheme
import com.golove.glmusic.ui.theme.LocalGlThemePalette
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

enum class RootTab(
    val label: String,
    val icon: ImageVector
) {
    DISCOVER("发现", Icons.Rounded.Explore),
    LIBRARY("音乐库", Icons.Rounded.LibraryMusic),
    SEARCH("搜索", Icons.Rounded.Search)
}

sealed interface DetailRoute {
    data class PlaylistDetail(val playlistId: Long) : DetailRoute
    data class AlbumDetail(val albumId: Long) : DetailRoute
    data class ArtistDetail(val artistId: Long) : DetailRoute
    data class CustomPlaylistDetail(val playlistId: String) : DetailRoute
}

@Composable
fun GlMusicApp(
    container: AppContainer,
    onSystemBarDarkContentChanged: (useDarkBackdrop: Boolean) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    val themeId by container.preferences.themeIdFlow
        .collectAsStateWithLifecycle(AppPreferences.DEFAULT_THEME_ID)
    val appearanceMode by container.preferences.appearanceModeFlow
        .collectAsStateWithLifecycle(AppPreferences.DEFAULT_APPEARANCE_MODE)

    val playerState by container.playerController.uiState.collectAsStateWithLifecycle()
    val accountProfile by container.ncmService.accountProfile.collectAsStateWithLifecycle()
    val favoriteIds by container.libraryRepository.favoriteSongIdsFlow.collectAsStateWithLifecycle(emptySet())
    val downloadedIds by container.libraryRepository.downloadedSongIds.collectAsStateWithLifecycle()
    val downloadingIds by container.libraryRepository.downloadingIds.collectAsStateWithLifecycle()

    var selectedTab by rememberSaveable { mutableStateOf(RootTab.DISCOVER) }
    val detailStack = remember { mutableStateListOf<DetailRoute>() }

    var showNowPlaying by remember { mutableStateOf(false) }
    var showQueueSheet by remember { mutableStateOf(false) }
    var showThemePicker by remember { mutableStateOf(false) }
    var showAccountSheet by remember { mutableStateOf(false) }
    var songForPlaylistSheet by remember { mutableStateOf<NCMSong?>(null) }

    var userCreatedPlaylists by remember { mutableStateOf<List<NCMPlaylist>>(emptyList()) }
    var userSubscribedPlaylists by remember { mutableStateOf<List<NCMPlaylist>>(emptyList()) }
    var userPlaylistsLoading by remember { mutableStateOf(false) }
    var toastMessage by remember { mutableStateOf<String?>(null) }

    // Android 13+ notification permission (non-blocking)
    var askedNotificationPermission by rememberSaveable { mutableStateOf(false) }
    val notificationLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { /* non-blocking */ }

    LaunchedEffect(Unit) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !askedNotificationPermission) {
            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                askedNotificationPermission = true
                notificationLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
        runCatching { container.ncmService.fetchAccountProfile() }
    }

    val refreshUserPlaylists: () -> Unit = remember(container) {
        {
            val uid = container.ncmService.accountProfile.value?.userId
            if (uid != null && uid > 0L) {
                scope.launch {
                    userPlaylistsLoading = true
                    runCatching {
                        container.ncmService.fetchUserPlaylists(uid)
                    }.onSuccess { (created, subscribed) ->
                        userCreatedPlaylists = created
                        userSubscribedPlaylists = subscribed
                    }
                    userPlaylistsLoading = false
                }
            } else {
                userCreatedPlaylists = emptyList()
                userSubscribedPlaylists = emptyList()
            }
        }
    }

    LaunchedEffect(accountProfile?.userId) {
        refreshUserPlaylists()
    }

    LaunchedEffect(toastMessage) {
        if (toastMessage != null) {
            delay(2600L)
            toastMessage = null
        }
    }

    // Predictive back handling for overlays and detail stack
    BackHandler(enabled = showNowPlaying || detailStack.isNotEmpty() || selectedTab != RootTab.DISCOVER) {
        when {
            showNowPlaying -> showNowPlaying = false
            detailStack.isNotEmpty() -> detailStack.removeAt(detailStack.lastIndex)
            selectedTab != RootTab.DISCOVER -> selectedTab = RootTab.DISCOVER
        }
    }

    val pushDetail: (DetailRoute) -> Unit = { route ->
        if (detailStack.lastOrNull() != route) {
            detailStack.add(route)
        }
    }

    GlMusicTheme(
        themeId = themeId,
        appearanceMode = appearanceMode
    ) {
        val palette = LocalGlThemePalette.current

        val isNowPlayingVisible = showNowPlaying && playerState.currentSong != null
        LaunchedEffect(palette.isDark, isNowPlayingVisible) {
            onSystemBarDarkContentChanged(palette.isDark || isNowPlayingVisible)
        }

        val navBarInsetBottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
        val hasMiniPlayer = playerState.currentSong != null
        val contentBottomPadding = navBarInsetBottom + 78.dp + if (hasMiniPlayer) 70.dp else 0.dp

        Box(modifier = Modifier.fillMaxSize()) {
            AppPageBackground {
                val activeDetail = detailStack.lastOrNull()
                if (activeDetail != null) {
                    when (activeDetail) {
                        is DetailRoute.PlaylistDetail -> PlaylistDetailScreen(
                            playlistId = activeDetail.playlistId,
                            container = container,
                            bottomPadding = contentBottomPadding,
                            onBack = { detailStack.removeAt(detailStack.lastIndex) },
                            onAddToPlaylist = { songForPlaylistSheet = it },
                            onOpenArtist = { aid -> pushDetail(DetailRoute.ArtistDetail(aid)) },
                            onOpenAlbum = { albId -> pushDetail(DetailRoute.AlbumDetail(albId)) }
                        )
                        is DetailRoute.AlbumDetail -> AlbumDetailScreen(
                            albumId = activeDetail.albumId,
                            container = container,
                            bottomPadding = contentBottomPadding,
                            onBack = { detailStack.removeAt(detailStack.lastIndex) },
                            onOpenArtist = { aid -> pushDetail(DetailRoute.ArtistDetail(aid)) },
                            onAddToPlaylist = { songForPlaylistSheet = it }
                        )
                        is DetailRoute.ArtistDetail -> ArtistDetailScreen(
                            artistId = activeDetail.artistId,
                            container = container,
                            bottomPadding = contentBottomPadding,
                            onBack = { detailStack.removeAt(detailStack.lastIndex) },
                            onOpenAlbum = { albId -> pushDetail(DetailRoute.AlbumDetail(albId)) },
                            onAddToPlaylist = { songForPlaylistSheet = it }
                        )
                        is DetailRoute.CustomPlaylistDetail -> CustomPlaylistDetailScreen(
                            playlistId = activeDetail.playlistId,
                            container = container,
                            bottomPadding = contentBottomPadding,
                            onBack = { detailStack.removeAt(detailStack.lastIndex) },
                            onAddToPlaylist = { songForPlaylistSheet = it },
                            onOpenArtist = { aid -> pushDetail(DetailRoute.ArtistDetail(aid)) },
                            onOpenAlbum = { albId -> pushDetail(DetailRoute.AlbumDetail(albId)) }
                        )
                    }
                } else {
                    AnimatedContent(
                        targetState = selectedTab,
                        transitionSpec = { fadeIn() togetherWith fadeOut() },
                        label = "rootTab"
                    ) { tab ->
                        when (tab) {
                            RootTab.DISCOVER -> DiscoverScreen(
                                container = container,
                                accountProfile = accountProfile,
                                bottomPadding = contentBottomPadding,
                                onOpenThemePicker = { showThemePicker = true },
                                onOpenAccount = { showAccountSheet = true },
                                onOpenPlaylist = { id -> pushDetail(DetailRoute.PlaylistDetail(id)) },
                                onOpenAlbum = { id -> pushDetail(DetailRoute.AlbumDetail(id)) },
                                onOpenArtist = { id -> pushDetail(DetailRoute.ArtistDetail(id)) },
                                onAddToPlaylist = { songForPlaylistSheet = it }
                            )
                            RootTab.LIBRARY -> LibraryScreen(
                                container = container,
                                accountProfile = accountProfile,
                                userCreatedPlaylists = userCreatedPlaylists,
                                userSubscribedPlaylists = userSubscribedPlaylists,
                                userPlaylistsLoading = userPlaylistsLoading,
                                bottomPadding = contentBottomPadding,
                                onOpenThemePicker = { showThemePicker = true },
                                onOpenAccount = { showAccountSheet = true },
                                onRefreshUserPlaylists = refreshUserPlaylists,
                                onOpenOnlinePlaylist = { id -> pushDetail(DetailRoute.PlaylistDetail(id)) },
                                onOpenCustomPlaylist = { id -> pushDetail(DetailRoute.CustomPlaylistDetail(id)) },
                                onOpenAlbum = { id -> pushDetail(DetailRoute.AlbumDetail(id)) },
                                onOpenArtist = { id -> pushDetail(DetailRoute.ArtistDetail(id)) },
                                onAddToPlaylist = { songForPlaylistSheet = it }
                            )
                            RootTab.SEARCH -> SearchScreen(
                                container = container,
                                accountProfile = accountProfile,
                                bottomPadding = contentBottomPadding,
                                onOpenThemePicker = { showThemePicker = true },
                                onOpenAccount = { showAccountSheet = true },
                                onOpenPlaylist = { id -> pushDetail(DetailRoute.PlaylistDetail(id)) },
                                onOpenAlbum = { id -> pushDetail(DetailRoute.AlbumDetail(id)) },
                                onOpenArtist = { id -> pushDetail(DetailRoute.ArtistDetail(id)) },
                                onAddToPlaylist = { songForPlaylistSheet = it }
                            )
                        }
                    }
                }
            }

            // Floating MiniPlayerBar + Floating Bottom Navigation Bar
            Column(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 14.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (playerState.currentSong != null) {
                    MiniPlayerBar(
                        playerState = playerState,
                        onOpenNowPlaying = { showNowPlaying = true },
                        onTogglePlayPause = { container.playerController.togglePlayPause() },
                        onPlayNext = { container.playerController.playNext() },
                        onOpenQueue = { showQueueSheet = true }
                    )
                }

                FloatingBottomNavBar(
                    selectedTab = selectedTab,
                    onSelectTab = { tab ->
                        if (detailStack.isNotEmpty()) {
                            detailStack.clear()
                        }
                        selectedTab = tab
                    }
                )
            }

            // Floating playback error or info banner
            val bannerMessage = playerState.errorMessage ?: toastMessage
            AnimatedVisibility(
                visible = bannerMessage != null,
                enter = fadeIn() + slideInVertically { -it },
                exit = fadeOut() + slideOutVertically { -it },
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .statusBarsPadding()
                    .padding(top = 56.dp, start = 16.dp, end = 16.dp)
            ) {
                FrostedCard(
                    cornerRadius = 16.dp,
                    backgroundColor = palette.surfaceFrostedStrong
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 14.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = bannerMessage.orEmpty(),
                            color = palette.textPrimary,
                            fontSize = 12.5.sp,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f)
                        )
                        if (playerState.errorMessage != null) {
                            Text(
                                text = "音源",
                                color = palette.accent,
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .clickable {
                                        container.playerController.clearError()
                                        showAccountSheet = true
                                    }
                                    .padding(horizontal = 8.dp, vertical = 4.dp)
                            )
                        }
                        IconButton(
                            onClick = {
                                container.playerController.clearError()
                                toastMessage = null
                            },
                            modifier = Modifier.size(28.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Close,
                                contentDescription = "关闭",
                                tint = palette.textTertiary,
                                modifier = Modifier.size(16.dp)
                            )
                        }
                    }
                }
            }

            // Full-screen NowPlayingSheet
            AnimatedVisibility(
                visible = showNowPlaying && playerState.currentSong != null,
                enter = slideInVertically(initialOffsetY = { it }) + fadeIn(),
                exit = slideOutVertically(targetOffsetY = { it }) + fadeOut()
            ) {
                val song = playerState.currentSong
                if (song != null) {
                    val onlineId = song.onlineSongId ?: song.id
                    NowPlayingSheet(
                        playerState = playerState,
                        isFavorite = favoriteIds.contains(song.id),
                        isDownloaded = downloadedIds.contains(onlineId),
                        isDownloading = downloadingIds.contains(onlineId),
                        onClose = { showNowPlaying = false },
                        onTogglePlayPause = { container.playerController.togglePlayPause() },
                        onPlayPrevious = { container.playerController.playPrevious() },
                        onPlayNext = { container.playerController.playNext() },
                        onSeekTo = { sec -> container.playerController.seekTo(sec) },
                        onCyclePlaybackMode = { container.playerController.cyclePlaybackMode() },
                        onSelectQuality = { q -> container.playerController.setSoundQuality(q) },
                        onToggleFavorite = {
                            scope.launch { container.libraryRepository.toggleFavorite(song) }
                        },
                        onDownload = {
                            container.libraryRepository.downloadSong(song)
                            toastMessage = "已加入下载队列：${song.name}"
                        },
                        onOpenAddToPlaylist = { songForPlaylistSheet = song },
                        onOpenQueue = { showQueueSheet = true },
                        onOpenArtist = { artistId ->
                            showNowPlaying = false
                            pushDetail(DetailRoute.ArtistDetail(artistId))
                        },
                        onOpenAlbum = { albumId ->
                            showNowPlaying = false
                            pushDetail(DetailRoute.AlbumDetail(albumId))
                        },
                        onOpenSourceSettings = { showAccountSheet = true }
                    )
                }
            }
        }

        // Bottom Sheets
        if (showQueueSheet) {
            QueueSheet(
                playerState = playerState,
                onSelectIndex = { idx ->
                    container.playerController.playQueue(playerState.queue, idx)
                },
                onRemoveIndex = { idx ->
                    container.playerController.removeFromQueue(idx)
                },
                onCycleMode = { container.playerController.cyclePlaybackMode() },
                onDismiss = { showQueueSheet = false }
            )
        }

        songForPlaylistSheet?.let { targetSong ->
            AddToPlaylistSheet(
                song = targetSong,
                libraryRepository = container.libraryRepository,
                onAdded = { playlistName ->
                    toastMessage = "已添加到「$playlistName」"
                },
                onDismiss = { songForPlaylistSheet = null }
            )
        }

        if (showThemePicker) {
            ThemePickerSheet(
                currentThemeId = themeId,
                currentAppearanceMode = appearanceMode,
                onSelectTheme = { chosen ->
                    scope.launch { container.preferences.setThemeId(chosen.id) }
                },
                onSelectAppearance = { mode ->
                    scope.launch { container.preferences.setAppearanceMode(mode.rawValue) }
                },
                onDismiss = { showThemePicker = false }
            )
        }

        if (showAccountSheet) {
            AccountAndUnblockSheet(
                container = container,
                syncedPlaylistCount = userCreatedPlaylists.size + userSubscribedPlaylists.size,
                onLoginSucceeded = {
                    toastMessage = "网易云账号登录成功"
                    refreshUserPlaylists()
                },
                onDismiss = { showAccountSheet = false }
            )
        }
    }
}

@Composable
private fun FloatingBottomNavBar(
    selectedTab: RootTab,
    onSelectTab: (RootTab) -> Unit
) {
    val palette = LocalGlThemePalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(60.dp)
            .clip(CircleShape)
            .background(palette.surfaceFrostedStrong, CircleShape)
            .border(0.8.dp, palette.surfaceBorder, CircleShape)
            .padding(horizontal = 8.dp),
        horizontalArrangement = Arrangement.SpaceEvenly,
        verticalAlignment = Alignment.CenterVertically
    ) {
        RootTab.entries.forEach { tab ->
            val selected = tab == selectedTab
            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(46.dp)
                    .clip(CircleShape)
                    .background(if (selected) palette.accentSoft else Color.Transparent)
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null
                    ) { onSelectTab(tab) },
                contentAlignment = Alignment.Center
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.Center
                ) {
                    Icon(
                        imageVector = tab.icon,
                        contentDescription = tab.label,
                        tint = if (selected) palette.accent else palette.textSecondary,
                        modifier = Modifier.size(21.dp)
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    Text(
                        text = tab.label,
                        color = if (selected) palette.accent else palette.textSecondary,
                        fontSize = 13.5.sp,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                    )
                }
            }
        }
    }
}
