package com.golove.glmusic.ui.screens.detail

import androidx.compose.foundation.background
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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.BookmarkBorder
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.golove.glmusic.AppContainer
import com.golove.glmusic.model.NCMFormatters
import com.golove.glmusic.model.NCMPlaylist
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.ui.components.AppPageBackground
import com.golove.glmusic.ui.components.ArtworkImage
import com.golove.glmusic.ui.components.EmptyOrErrorCard
import com.golove.glmusic.ui.components.FrostedCapsule
import com.golove.glmusic.ui.components.FrostedCard
import com.golove.glmusic.ui.components.SongRowItem
import com.golove.glmusic.ui.theme.LocalGlThemePalette
import kotlinx.coroutines.launch

@Composable
fun PlaylistDetailScreen(
    playlistId: Long,
    container: AppContainer,
    bottomPadding: Dp,
    onBack: () -> Unit,
    onAddToPlaylist: (NCMSong) -> Unit,
    onOpenArtist: (Long) -> Unit,
    onOpenAlbum: (Long) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val playerState by container.playerController.uiState.collectAsStateWithLifecycle()
    val favoriteIds by container.libraryRepository.favoriteSongIdsFlow.collectAsStateWithLifecycle(emptySet())
    val downloadedIds by container.libraryRepository.downloadedSongIds.collectAsStateWithLifecycle()
    val downloadingIds by container.libraryRepository.downloadingIds.collectAsStateWithLifecycle()
    val isSaved by container.libraryRepository.isOnlinePlaylistSavedFlow(playlistId)
        .collectAsStateWithLifecycle(false)

    var playlist by remember(playlistId) { mutableStateOf<NCMPlaylist?>(null) }
    var tracks by remember(playlistId) { mutableStateOf<List<NCMSong>>(emptyList()) }
    var allTrackIds by remember(playlistId) { mutableStateOf<List<Long>>(emptyList()) }
    var isLoading by remember(playlistId) { mutableStateOf(true) }
    var isLoadingMore by remember(playlistId) { mutableStateOf(false) }
    var errorMsg by remember(playlistId) { mutableStateOf<String?>(null) }
    var reloadNonce by remember(playlistId) { mutableStateOf(0) }

    val listState = rememberLazyListState()

    LaunchedEffect(playlistId, reloadNonce) {
        isLoading = true
        errorMsg = null
        runCatching {
            container.ncmService.fetchPlaylistDetail(playlistId)
        }.onSuccess { result ->
            playlist = result.playlist
            tracks = result.tracks
            allTrackIds = result.allTrackIds
        }.onFailure { err ->
            errorMsg = err.message ?: "加载歌单失败"
        }
        isLoading = false
    }

    val hasMoreTracks = tracks.size < allTrackIds.size
    val shouldLoadMore by remember {
        derivedStateOf {
            val lastVisible = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            val total = listState.layoutInfo.totalItemsCount
            total > 0 && lastVisible >= total - 6
        }
    }

    LaunchedEffect(shouldLoadMore, hasMoreTracks, tracks.size) {
        if (shouldLoadMore && hasMoreTracks && !isLoading && !isLoadingMore) {
            isLoadingMore = true
            val nextBatchIds = allTrackIds.drop(tracks.size).take(100)
            if (nextBatchIds.isNotEmpty()) {
                runCatching {
                    container.ncmService.fetchSongsByIds(nextBatchIds)
                }.onSuccess { moreSongs ->
                    val existingIds = tracks.map { it.id }.toHashSet()
                    val uniqueMore = moreSongs.filterNot { existingIds.contains(it.id) }
                    tracks = tracks + uniqueMore
                }
            }
            isLoadingMore = false
        }
    }

    AppPageBackground {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
        ) {
            // Top bar
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                FrostedCapsule(
                    onClick = onBack,
                    backgroundColor = palette.surfaceFrostedStrong
                ) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                        contentDescription = "返回",
                        tint = palette.textPrimary,
                        modifier = Modifier
                            .padding(8.dp)
                            .size(20.dp)
                    )
                }
                Spacer(modifier = Modifier.width(12.dp))
                Text(
                    text = playlist?.name ?: "歌单详情",
                    color = palette.textPrimary,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
            }

            when {
                isLoading -> {
                    Box(
                        modifier = Modifier.fillMaxSize(),
                        contentAlignment = Alignment.Center
                    ) {
                        CircularProgressIndicator(color = palette.accent)
                    }
                }
                errorMsg != null && playlist == null -> {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(20.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        EmptyOrErrorCard(
                            message = errorMsg.orEmpty(),
                            actionLabel = "重试",
                            onAction = { reloadNonce++ }
                        )
                    }
                }
                else -> {
                    LazyColumn(
                        state = listState,
                        contentPadding = PaddingValues(
                            start = 16.dp,
                            end = 16.dp,
                            top = 6.dp,
                            bottom = bottomPadding + 20.dp
                        ),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                        modifier = Modifier.fillMaxSize()
                    ) {
                        item(key = "header") {
                            val pl = playlist
                            FrostedCard(cornerRadius = 22.dp) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(16.dp),
                                    verticalArrangement = Arrangement.spacedBy(14.dp)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(14.dp)
                                    ) {
                                        ArtworkImage(
                                            url = pl?.coverLargeUrl ?: pl?.coverUrl,
                                            contentDescription = pl?.name,
                                            modifier = Modifier.size(116.dp),
                                            cornerRadius = 18.dp
                                        )
                                        Column(
                                            modifier = Modifier.weight(1f),
                                            verticalArrangement = Arrangement.spacedBy(6.dp)
                                        ) {
                                            Text(
                                                text = pl?.name ?: "精选歌单",
                                                color = palette.textPrimary,
                                                fontSize = 18.sp,
                                                fontWeight = FontWeight.Bold,
                                                maxLines = 2,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                            if (!pl?.creatorName.isNullOrBlank()) {
                                                Text(
                                                    text = "创建者 · ${pl?.creatorName}",
                                                    color = palette.textSecondary,
                                                    fontSize = 12.5.sp,
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis
                                                )
                                            }
                                            val metaParts = buildList {
                                                if ((pl?.playCount ?: 0L) > 0L) {
                                                    add("${NCMFormatters.formatCount(pl!!.playCount)} 播放")
                                                }
                                                val totalCount = maxOf(pl?.trackCount ?: 0, allTrackIds.size, tracks.size)
                                                if (totalCount > 0) {
                                                    add("$totalCount 首")
                                                }
                                            }.joinToString(" · ")
                                            if (metaParts.isNotEmpty()) {
                                                Text(
                                                    text = metaParts,
                                                    color = palette.textTertiary,
                                                    fontSize = 12.sp
                                                )
                                            }
                                            if (!pl?.description.isNullOrBlank()) {
                                                Text(
                                                    text = pl?.description.orEmpty(),
                                                    color = palette.textSecondary,
                                                    fontSize = 12.sp,
                                                    maxLines = 2,
                                                    overflow = TextOverflow.Ellipsis
                                                )
                                            }
                                        }
                                    }

                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                                    ) {
                                        Button(
                                            enabled = tracks.isNotEmpty(),
                                            onClick = { container.playerController.playQueue(tracks, 0) },
                                            shape = CircleShape,
                                            colors = ButtonDefaults.buttonColors(
                                                containerColor = palette.accent,
                                                contentColor = Color.White
                                            ),
                                            modifier = Modifier.weight(1f)
                                        ) {
                                            Icon(
                                                imageVector = Icons.Rounded.PlayArrow,
                                                contentDescription = null,
                                                modifier = Modifier.size(18.dp)
                                            )
                                            Spacer(modifier = Modifier.width(4.dp))
                                            Text("播放全部", fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
                                        }

                                        if (pl != null) {
                                            OutlinedButton(
                                                onClick = {
                                                    scope.launch {
                                                        container.libraryRepository.toggleSaveOnlinePlaylist(pl)
                                                    }
                                                },
                                                shape = CircleShape,
                                                modifier = Modifier.weight(1f)
                                            ) {
                                                Icon(
                                                    imageVector = if (isSaved) Icons.Rounded.Bookmark else Icons.Rounded.BookmarkBorder,
                                                    contentDescription = null,
                                                    tint = palette.accent,
                                                    modifier = Modifier.size(18.dp)
                                                )
                                                Spacer(modifier = Modifier.width(4.dp))
                                                Text(
                                                    text = if (isSaved) "已收藏" else "收藏歌单",
                                                    color = palette.textPrimary,
                                                    fontSize = 13.5.sp
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                            Spacer(modifier = Modifier.height(6.dp))
                        }

                        itemsIndexed(
                            items = tracks,
                            key = { idx, song -> "${song.id}-$idx" }
                        ) { index, song ->
                            SongRowItem(
                                song = song,
                                isPlaying = playerState.currentSong?.id == song.id,
                                isFavorite = favoriteIds.contains(song.id),
                                isDownloaded = downloadedIds.contains(song.onlineSongId ?: song.id),
                                isDownloading = downloadingIds.contains(song.onlineSongId ?: song.id),
                                indexNumber = index + 1,
                                onClick = { container.playerController.playSong(song, queue = tracks) },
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

                        if (isLoadingMore || hasMoreTracks) {
                            item(key = "loadingMore") {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = 14.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    if (isLoadingMore) {
                                        CircularProgressIndicator(
                                            modifier = Modifier.size(22.dp),
                                            color = palette.accent,
                                            strokeWidth = 2.dp
                                        )
                                    } else {
                                        Text(
                                            text = "正在加载更多曲目 (${tracks.size}/${allTrackIds.size})",
                                            color = palette.textTertiary,
                                            fontSize = 12.sp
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
