package com.golove.glmusic.ui.screens.library

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.Clear
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material.icons.rounded.LibraryMusic
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.golove.glmusic.AppContainer
import com.golove.glmusic.model.AccountProfile
import com.golove.glmusic.model.NCMPlaylist
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.ui.components.AlbumGridCard
import com.golove.glmusic.ui.components.ArtworkImage
import com.golove.glmusic.ui.components.CapsuleTabBar
import com.golove.glmusic.ui.components.EmptyOrErrorCard
import com.golove.glmusic.ui.components.FloatingTopHeader
import com.golove.glmusic.ui.components.FrostedCard
import com.golove.glmusic.ui.components.SectionTitle
import com.golove.glmusic.ui.components.SongRowItem
import com.golove.glmusic.ui.theme.LocalGlThemePalette
import kotlinx.coroutines.launch

@Composable
fun LibraryScreen(
    container: AppContainer,
    accountProfile: AccountProfile?,
    userCreatedPlaylists: List<NCMPlaylist>,
    userSubscribedPlaylists: List<NCMPlaylist>,
    userPlaylistsLoading: Boolean,
    bottomPadding: Dp,
    onOpenThemePicker: () -> Unit,
    onOpenAccount: () -> Unit,
    onRefreshUserPlaylists: () -> Unit,
    onOpenOnlinePlaylist: (Long) -> Unit,
    onOpenCustomPlaylist: (String) -> Unit,
    onOpenAlbum: (Long) -> Unit,
    onOpenArtist: (Long) -> Unit,
    onAddToPlaylist: (NCMSong) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val tabs = remember { listOf("本地音乐", "自建歌单", "专辑") }
    val pagerState = rememberPagerState(initialPage = 0, pageCount = { tabs.size })

    Column(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding()
    ) {
        FloatingTopHeader(
            title = "我的音乐库",
            palette = palette,
            accountProfile = accountProfile,
            onOpenThemePicker = onOpenThemePicker,
            onOpenAccount = onOpenAccount
        )

        CapsuleTabBar(
            tabs = tabs,
            selectedIndex = pagerState.currentPage,
            onSelect = { idx -> scope.launch { pagerState.animateScrollToPage(idx) } },
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp)
        )

        HorizontalPager(
            state = pagerState,
            modifier = Modifier.weight(1f)
        ) { page ->
            when (page) {
                0 -> LocalMusicTab(
                    container = container,
                    bottomPadding = bottomPadding,
                    onAddToPlaylist = onAddToPlaylist,
                    onOpenArtist = onOpenArtist,
                    onOpenAlbum = onOpenAlbum
                )
                1 -> PlaylistsLibraryTab(
                    container = container,
                    accountProfile = accountProfile,
                    userCreatedPlaylists = userCreatedPlaylists,
                    userSubscribedPlaylists = userSubscribedPlaylists,
                    userPlaylistsLoading = userPlaylistsLoading,
                    bottomPadding = bottomPadding,
                    onRefreshUserPlaylists = onRefreshUserPlaylists,
                    onOpenCustomPlaylist = onOpenCustomPlaylist,
                    onOpenOnlinePlaylist = onOpenOnlinePlaylist
                )
                2 -> AlbumsLibraryTab(
                    container = container,
                    bottomPadding = bottomPadding,
                    onOpenAlbum = onOpenAlbum
                )
            }
        }
    }
}

@Composable
private fun LocalMusicTab(
    container: AppContainer,
    bottomPadding: Dp,
    onAddToPlaylist: (NCMSong) -> Unit,
    onOpenArtist: (Long) -> Unit,
    onOpenAlbum: (Long) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val localEntities by container.libraryRepository.localTracksFlow.collectAsStateWithLifecycle(emptyList())
    val playerState by container.playerController.uiState.collectAsStateWithLifecycle()
    val favoriteIds by container.libraryRepository.favoriteSongIdsFlow.collectAsStateWithLifecycle(emptySet())
    val downloadedIds by container.libraryRepository.downloadedSongIds.collectAsStateWithLifecycle()
    val downloadingIds by container.libraryRepository.downloadingIds.collectAsStateWithLifecycle()

    var filterText by remember { mutableStateOf("") }
    var scanning by remember { mutableStateOf(false) }
    var scanNotice by remember { mutableStateOf<String?>(null) }

    val audioPermission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        Manifest.permission.READ_MEDIA_AUDIO
    } else {
        Manifest.permission.READ_EXTERNAL_STORAGE
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            scope.launch {
                scanning = true
                val scanned = container.libraryRepository.scanDeviceAudio()
                scanning = false
                scanNotice = "已扫描到 ${scanned.size} 首本地音频"
            }
        } else {
            scanNotice = "未授予音频读取权限，请在系统设置中允许访问"
        }
    }

    val allSongs = remember(localEntities) { localEntities.map { it.toNCMSong() } }
    val filteredSongs = remember(allSongs, filterText) {
        val q = filterText.trim().lowercase()
        if (q.isEmpty()) allSongs
        else allSongs.filter {
            it.name.lowercase().contains(q) ||
                it.artistsText.lowercase().contains(q) ||
                it.albumName.lowercase().contains(q)
        }
    }

    LazyColumn(
        contentPadding = PaddingValues(
            start = 16.dp,
            end = 16.dp,
            top = 10.dp,
            bottom = bottomPadding + 20.dp
        ),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.fillMaxSize()
    ) {
        item(key = "controls") {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Button(
                        enabled = !scanning,
                        onClick = {
                            if (container.libraryRepository.hasAudioReadPermission()) {
                                scope.launch {
                                    scanning = true
                                    val scanned = container.libraryRepository.scanDeviceAudio()
                                    scanning = false
                                    scanNotice = "已扫描到 ${scanned.size} 首本地音频"
                                }
                            } else {
                                permissionLauncher.launch(audioPermission)
                            }
                        },
                        shape = CircleShape,
                        colors = ButtonDefaults.buttonColors(
                            containerColor = palette.accent,
                            contentColor = Color.White
                        ),
                        modifier = Modifier.weight(1f)
                    ) {
                        if (scanning) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(16.dp),
                                color = Color.White,
                                strokeWidth = 2.dp
                            )
                        } else {
                            Icon(
                                imageVector = Icons.Rounded.FolderOpen,
                                contentDescription = null,
                                modifier = Modifier.size(17.dp)
                            )
                        }
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            text = if (scanning) "正在扫描..." else "扫描本地音乐",
                            fontSize = 13.5.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                    }

                    if (filteredSongs.isNotEmpty()) {
                        Button(
                            onClick = { container.playerController.playQueue(filteredSongs, 0) },
                            shape = CircleShape,
                            colors = ButtonDefaults.buttonColors(
                                containerColor = palette.surfaceFrostedStrong,
                                contentColor = palette.textPrimary
                            )
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.PlayArrow,
                                contentDescription = null,
                                tint = palette.accent,
                                modifier = Modifier.size(18.dp)
                            )
                            Spacer(modifier = Modifier.width(4.dp))
                            Text("全部播放", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }

                if (scanNotice != null) {
                    Text(
                        text = scanNotice.orEmpty(),
                        color = palette.accent,
                        fontSize = 12.sp,
                        modifier = Modifier.padding(horizontal = 4.dp)
                    )
                }

                // Filter box
                FrostedCard(cornerRadius = 16.dp) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Search,
                            contentDescription = null,
                            tint = palette.textTertiary,
                            modifier = Modifier.size(18.dp)
                        )
                        Spacer(modifier = Modifier.width(8.dp))
                        Box(modifier = Modifier.weight(1f)) {
                            if (filterText.isEmpty()) {
                                Text(
                                    text = "筛选本地歌曲、歌手或专辑 (${allSongs.size})",
                                    color = palette.textTertiary,
                                    fontSize = 13.5.sp
                                )
                            }
                            BasicTextField(
                                value = filterText,
                                onValueChange = { filterText = it },
                                singleLine = true,
                                textStyle = TextStyle(
                                    color = palette.textPrimary,
                                    fontSize = 14.sp
                                ),
                                cursorBrush = SolidColor(palette.accent),
                                modifier = Modifier.fillMaxWidth()
                            )
                        }
                        if (filterText.isNotEmpty()) {
                            Icon(
                                imageVector = Icons.Rounded.Clear,
                                contentDescription = "清除",
                                tint = palette.textTertiary,
                                modifier = Modifier
                                    .size(18.dp)
                                    .clickable { filterText = "" }
                            )
                        }
                    }
                }
            }
        }

        if (filteredSongs.isEmpty()) {
            item(key = "emptyLocal") {
                EmptyOrErrorCard(
                    message = if (allSongs.isEmpty()) {
                        "暂无本地或已下载歌曲\n点击上方「扫描本地音乐」导入设备音频，或在在线曲目中点击下载"
                    } else {
                        "没有匹配的本地歌曲"
                    },
                    icon = Icons.Rounded.LibraryMusic
                )
            }
        } else {
            itemsIndexed(
                items = filteredSongs,
                key = { idx, song -> "${song.localTrackId ?: song.id}-$idx" }
            ) { index, song ->
                val onlineId = song.onlineSongId
                val isDownloadedTrack = song.localTrackId?.startsWith("dl-") == true && onlineId != null
                SongRowItem(
                    song = song,
                    isPlaying = playerState.currentSong?.id == song.id,
                    isFavorite = favoriteIds.contains(song.id),
                    isDownloaded = isDownloadedTrack || (onlineId != null && downloadedIds.contains(onlineId)),
                    isDownloading = onlineId != null && downloadingIds.contains(onlineId),
                    indexNumber = index + 1,
                    onClick = { container.playerController.playSong(song, queue = filteredSongs) },
                    onToggleFavorite = {
                        scope.launch { container.libraryRepository.toggleFavorite(song) }
                    },
                    onAddToPlaylist = { onAddToPlaylist(song) },
                    onDeleteDownload = if (isDownloadedTrack) {
                        {
                            scope.launch {
                                container.libraryRepository.deleteDownloadedSong(onlineId)
                            }
                        }
                    } else null,
                    onGoToArtist = song.primaryArtistId?.let { aid -> { onOpenArtist(aid) } },
                    onGoToAlbum = if (song.albumId > 0L) {
                        { onOpenAlbum(song.albumId) }
                    } else null
                )
            }
        }
    }
}

@Composable
private fun PlaylistsLibraryTab(
    container: AppContainer,
    accountProfile: AccountProfile?,
    userCreatedPlaylists: List<NCMPlaylist>,
    userSubscribedPlaylists: List<NCMPlaylist>,
    userPlaylistsLoading: Boolean,
    bottomPadding: Dp,
    onRefreshUserPlaylists: () -> Unit,
    onOpenCustomPlaylist: (String) -> Unit,
    onOpenOnlinePlaylist: (Long) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val customPlaylists by container.libraryRepository.customPlaylistsFlow.collectAsStateWithLifecycle(emptyList())
    val savedOnlinePlaylists by container.libraryRepository.savedOnlinePlaylistsFlow.collectAsStateWithLifecycle(emptyList())

    var showCreateDialog by remember { mutableStateOf(false) }

    LazyColumn(
        contentPadding = PaddingValues(
            start = 16.dp,
            end = 16.dp,
            top = 10.dp,
            bottom = bottomPadding + 20.dp
        ),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier.fillMaxSize()
    ) {
        item(key = "customHeader") {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                SectionTitle(title = "自建歌单", modifier = Modifier.weight(1f))
                Row(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(palette.accentSoft)
                        .clickable { showCreateDialog = true }
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Add,
                        contentDescription = null,
                        tint = palette.accent,
                        modifier = Modifier.size(16.dp)
                    )
                    Text(
                        text = "新建歌单",
                        color = palette.accent,
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }

        items(customPlaylists, key = { "custom-${it.id}" }) { pl ->
            FrostedCard(
                cornerRadius = 16.dp,
                onClick = { onOpenCustomPlaylist(pl.id) }
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(50.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(
                                if (pl.isFavorites) Color(0xFFFA2D48).copy(alpha = 0.15f)
                                else palette.accentSoft
                            ),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            imageVector = if (pl.isFavorites) Icons.Rounded.Favorite else Icons.AutoMirrored.Rounded.QueueMusic,
                            contentDescription = null,
                            tint = if (pl.isFavorites) Color(0xFFFA2D48) else palette.accent,
                            modifier = Modifier.size(24.dp)
                        )
                    }
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = pl.name,
                            color = palette.textPrimary,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                        Text(
                            text = if (pl.isFavorites) "红心收藏歌单" else pl.summary.ifBlank { "本地自建歌单" },
                            color = palette.textSecondary,
                            fontSize = 12.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }

        if (savedOnlinePlaylists.isNotEmpty()) {
            item(key = "savedOnlineTitle") {
                Spacer(modifier = Modifier.height(6.dp))
                SectionTitle(title = "本地收藏歌单", subtitle = "${savedOnlinePlaylists.size} 个")
            }
            items(savedOnlinePlaylists, key = { "saved-${it.playlistId}" }) { saved ->
                OnlinePlaylistRow(
                    playlist = saved.toNCMPlaylist(),
                    onClick = { onOpenOnlinePlaylist(saved.playlistId) }
                )
            }
        }

        if (accountProfile != null) {
            item(key = "ncmAccountPlaylistsHeader") {
                Spacer(modifier = Modifier.height(6.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    SectionTitle(
                        title = "网易云歌单 (${accountProfile.nickname})",
                        modifier = Modifier.weight(1f)
                    )
                    IconButton(
                        onClick = onRefreshUserPlaylists,
                        modifier = Modifier.size(32.dp)
                    ) {
                        if (userPlaylistsLoading) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(16.dp),
                                color = palette.accent,
                                strokeWidth = 2.dp
                            )
                        } else {
                            Icon(
                                imageVector = Icons.Rounded.Refresh,
                                contentDescription = "刷新歌单",
                                tint = palette.textSecondary,
                                modifier = Modifier.size(18.dp)
                            )
                        }
                    }
                }
            }

            if (userCreatedPlaylists.isNotEmpty()) {
                item(key = "createdLabel") {
                    Text(
                        text = "创建的歌单 (${userCreatedPlaylists.size})",
                        color = palette.textSecondary,
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
                items(userCreatedPlaylists, key = { "uc-${it.id}" }) { pl ->
                    OnlinePlaylistRow(
                        playlist = pl,
                        onClick = { onOpenOnlinePlaylist(pl.id) }
                    )
                }
            }

            if (userSubscribedPlaylists.isNotEmpty()) {
                item(key = "subLabel") {
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(
                        text = "收藏的歌单 (${userSubscribedPlaylists.size})",
                        color = palette.textSecondary,
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
                items(userSubscribedPlaylists, key = { "us-${it.id}" }) { pl ->
                    OnlinePlaylistRow(
                        playlist = pl,
                        onClick = { onOpenOnlinePlaylist(pl.id) }
                    )
                }
            }
        }
    }

    if (showCreateDialog) {
        var name by remember { mutableStateOf("") }
        var summary by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { showCreateDialog = false },
            title = { Text("新建歌单") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedTextField(
                        value = name,
                        onValueChange = { name = it },
                        label = { Text("歌单名称") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    OutlinedTextField(
                        value = summary,
                        onValueChange = { summary = it },
                        label = { Text("简介（可选）") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            },
            confirmButton = {
                TextButton(
                    enabled = name.isNotBlank(),
                    onClick = {
                        scope.launch {
                            container.libraryRepository.createCustomPlaylist(name, summary)
                            showCreateDialog = false
                        }
                    }
                ) {
                    Text("创建")
                }
            },
            dismissButton = {
                TextButton(onClick = { showCreateDialog = false }) {
                    Text("取消")
                }
            }
        )
    }
}

@Composable
private fun OnlinePlaylistRow(
    playlist: NCMPlaylist,
    onClick: () -> Unit
) {
    val palette = LocalGlThemePalette.current
    FrostedCard(
        cornerRadius = 16.dp,
        onClick = onClick
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            ArtworkImage(
                url = playlist.coverUrl,
                contentDescription = playlist.name,
                modifier = Modifier.size(52.dp),
                cornerRadius = 12.dp
            )
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = playlist.name,
                    color = palette.textPrimary,
                    fontSize = 14.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Spacer(modifier = Modifier.height(2.dp))
                val meta = buildList {
                    if (playlist.trackCount > 0) add("${playlist.trackCount} 首")
                    playlist.creatorName?.takeIf { it.isNotBlank() }?.let { add(it) }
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

@Composable
private fun AlbumsLibraryTab(
    container: AppContainer,
    bottomPadding: Dp,
    onOpenAlbum: (Long) -> Unit
) {
    val savedAlbums by container.libraryRepository.savedAlbumsFlow.collectAsStateWithLifecycle(emptyList())
    val albums = remember(savedAlbums) { savedAlbums.map { it.toNCMAlbum() } }

    if (albums.isEmpty()) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(20.dp),
            contentAlignment = Alignment.Center
        ) {
            EmptyOrErrorCard(
                message = "暂无收藏的专辑\n在专辑详情页点击「收藏专辑」即可加入这里",
                icon = Icons.Rounded.Album
            )
        }
    } else {
        val rows = remember(albums) { albums.chunked(2) }
        LazyColumn(
            contentPadding = PaddingValues(
                start = 16.dp,
                end = 16.dp,
                top = 12.dp,
                bottom = bottomPadding + 20.dp
            ),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            modifier = Modifier.fillMaxSize()
        ) {
            itemsIndexed(
                items = rows,
                key = { idx, row -> "lib-alb-$idx-${row.first().id}" }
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
