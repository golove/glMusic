package com.golove.glmusic.ui.screens.detail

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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.BookmarkBorder
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.golove.glmusic.AppContainer
import com.golove.glmusic.model.NCMAlbum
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
fun AlbumDetailScreen(
    albumId: Long,
    container: AppContainer,
    bottomPadding: Dp,
    onBack: () -> Unit,
    onOpenArtist: (Long) -> Unit,
    onAddToPlaylist: (NCMSong) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val playerState by container.playerController.uiState.collectAsStateWithLifecycle()
    val favoriteIds by container.libraryRepository.favoriteSongIdsFlow.collectAsStateWithLifecycle(emptySet())
    val downloadedIds by container.libraryRepository.downloadedSongIds.collectAsStateWithLifecycle()
    val downloadingIds by container.libraryRepository.downloadingIds.collectAsStateWithLifecycle()
    val isSaved by container.libraryRepository.isAlbumSavedFlow(albumId)
        .collectAsStateWithLifecycle(false)

    var album by remember(albumId) { mutableStateOf<NCMAlbum?>(null) }
    var tracks by remember(albumId) { mutableStateOf<List<NCMSong>>(emptyList()) }
    var isLoading by remember(albumId) { mutableStateOf(true) }
    var errorMsg by remember(albumId) { mutableStateOf<String?>(null) }
    var reloadNonce by remember(albumId) { mutableStateOf(0) }

    LaunchedEffect(albumId, reloadNonce) {
        isLoading = true
        errorMsg = null
        runCatching {
            container.ncmService.fetchAlbumDetail(albumId)
        }.onSuccess { (fetchedAlbum, fetchedSongs) ->
            album = fetchedAlbum
            tracks = fetchedSongs
        }.onFailure { err ->
            errorMsg = err.message ?: "加载专辑失败"
        }
        isLoading = false
    }

    AppPageBackground {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
        ) {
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
                    text = album?.name ?: "专辑详情",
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
                errorMsg != null && album == null -> {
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
                            val alb = album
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
                                            url = alb?.coverLargeUrl ?: alb?.coverUrl,
                                            contentDescription = alb?.name,
                                            modifier = Modifier.size(116.dp),
                                            cornerRadius = 18.dp,
                                            placeholderIcon = Icons.Rounded.Album
                                        )
                                        Column(
                                            modifier = Modifier.weight(1f),
                                            verticalArrangement = Arrangement.spacedBy(6.dp)
                                        ) {
                                            Text(
                                                text = alb?.name ?: "专辑",
                                                color = palette.textPrimary,
                                                fontSize = 18.sp,
                                                fontWeight = FontWeight.Bold,
                                                maxLines = 2,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                            if (!alb?.artistName.isNullOrBlank()) {
                                                val artistId = alb?.artistId
                                                Text(
                                                    text = alb?.artistName.orEmpty(),
                                                    color = if (artistId != null && artistId > 0L) palette.accent else palette.textSecondary,
                                                    fontSize = 13.5.sp,
                                                    fontWeight = FontWeight.SemiBold,
                                                    modifier = if (artistId != null && artistId > 0L) {
                                                        Modifier.clickable { onOpenArtist(artistId) }
                                                    } else Modifier
                                                )
                                            }
                                            val meta = buildList {
                                                alb?.publishDateText?.takeIf { it.isNotBlank() }?.let { add("发行 $it") }
                                                alb?.company?.takeIf { it.isNotBlank() }?.let { add(it) }
                                            }.joinToString(" · ")
                                            if (meta.isNotEmpty()) {
                                                Text(
                                                    text = meta,
                                                    color = palette.textTertiary,
                                                    fontSize = 12.sp,
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis
                                                )
                                            }
                                            if (!alb?.description.isNullOrBlank()) {
                                                Text(
                                                    text = alb?.description.orEmpty(),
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

                                        if (alb != null) {
                                            OutlinedButton(
                                                onClick = {
                                                    scope.launch {
                                                        container.libraryRepository.toggleSaveAlbum(alb)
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
                                                    text = if (isSaved) "已收藏" else "收藏专辑",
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
                                onGoToArtist = song.primaryArtistId?.let { aid -> { onOpenArtist(aid) } }
                            )
                        }
                    }
                }
            }
        }
    }
}
