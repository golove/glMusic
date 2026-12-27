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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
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
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.ui.components.AppPageBackground
import com.golove.glmusic.ui.components.EmptyOrErrorCard
import com.golove.glmusic.ui.components.FrostedCapsule
import com.golove.glmusic.ui.components.FrostedCard
import com.golove.glmusic.ui.components.SongRowItem
import com.golove.glmusic.ui.theme.LocalGlThemePalette
import kotlinx.coroutines.launch

@Composable
fun CustomPlaylistDetailScreen(
    playlistId: String,
    container: AppContainer,
    bottomPadding: Dp,
    onBack: () -> Unit,
    onAddToPlaylist: (NCMSong) -> Unit,
    onOpenArtist: (Long) -> Unit,
    onOpenAlbum: (Long) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val customPlaylists by container.libraryRepository.customPlaylistsFlow.collectAsStateWithLifecycle(emptyList())
    val songEntities by container.libraryRepository.observePlaylistSongs(playlistId)
        .collectAsStateWithLifecycle(emptyList())
    val playerState by container.playerController.uiState.collectAsStateWithLifecycle()
    val favoriteIds by container.libraryRepository.favoriteSongIdsFlow.collectAsStateWithLifecycle(emptySet())
    val downloadedIds by container.libraryRepository.downloadedSongIds.collectAsStateWithLifecycle()
    val downloadingIds by container.libraryRepository.downloadingIds.collectAsStateWithLifecycle()

    val playlist = customPlaylists.firstOrNull { it.id == playlistId }
    val songs = remember(songEntities) { songEntities.map { it.toNCMSong() } }
    var showDeleteConfirm by remember { mutableStateOf(false) }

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
                    text = playlist?.name ?: "自建歌单",
                    color = palette.textPrimary,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                if (playlist != null && !playlist.isFavorites) {
                    IconButton(onClick = { showDeleteConfirm = true }) {
                        Icon(
                            imageVector = Icons.Rounded.DeleteOutline,
                            contentDescription = "删除歌单",
                            tint = palette.textSecondary
                        )
                    }
                }
            }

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
                    FrostedCard(cornerRadius = 22.dp) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(14.dp)
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(14.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(84.dp)
                                        .clip(RoundedCornerShape(18.dp))
                                        .background(
                                            if (playlist?.isFavorites == true) Color(0xFFFA2D48).copy(alpha = 0.16f)
                                            else palette.accentSoft
                                        ),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        imageVector = if (playlist?.isFavorites == true) Icons.Rounded.Favorite else Icons.AutoMirrored.Rounded.QueueMusic,
                                        contentDescription = null,
                                        tint = if (playlist?.isFavorites == true) Color(0xFFFA2D48) else palette.accent,
                                        modifier = Modifier.size(38.dp)
                                    )
                                }
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = playlist?.name ?: "自建歌单",
                                        color = palette.textPrimary,
                                        fontSize = 19.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text(
                                        text = "共 ${songs.size} 首歌曲",
                                        color = palette.textSecondary,
                                        fontSize = 13.sp
                                    )
                                    if (!playlist?.summary.isNullOrBlank() && playlist?.isFavorites == false) {
                                        Spacer(modifier = Modifier.height(4.dp))
                                        Text(
                                            text = playlist.summary,
                                            color = palette.textTertiary,
                                            fontSize = 12.sp,
                                            maxLines = 2,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                }
                            }

                            Button(
                                enabled = songs.isNotEmpty(),
                                onClick = { container.playerController.playQueue(songs, 0) },
                                shape = CircleShape,
                                colors = ButtonDefaults.buttonColors(
                                    containerColor = palette.accent,
                                    contentColor = Color.White
                                ),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.PlayArrow,
                                    contentDescription = null,
                                    modifier = Modifier.size(18.dp)
                                )
                                Spacer(modifier = Modifier.width(4.dp))
                                Text("播放全部", fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
                            }
                        }
                    }
                    Spacer(modifier = Modifier.height(4.dp))
                }

                if (songs.isEmpty()) {
                    item(key = "empty") {
                        EmptyOrErrorCard(
                            message = "歌单还没有歌曲，去发现或搜索页添加喜欢的音乐吧"
                        )
                    }
                } else {
                    itemsIndexed(
                        items = songs,
                        key = { idx, song -> "${song.id}-$idx" }
                    ) { index, song ->
                        SongRowItem(
                            song = song,
                            isPlaying = playerState.currentSong?.id == song.id,
                            isFavorite = favoriteIds.contains(song.id),
                            isDownloaded = downloadedIds.contains(song.onlineSongId ?: song.id),
                            isDownloading = downloadingIds.contains(song.onlineSongId ?: song.id),
                            indexNumber = index + 1,
                            onClick = { container.playerController.playSong(song, queue = songs) },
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
                            onRemoveFromPlaylist = {
                                scope.launch {
                                    container.libraryRepository.removeSongFromPlaylist(playlistId, song.id)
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
        }
    }

    if (showDeleteConfirm) {
        AlertDialog(
            onDismissRequest = { showDeleteConfirm = false },
            title = { Text("删除歌单") },
            text = { Text("确定删除「${playlist?.name.orEmpty()}」吗？此操作不可撤销。") },
            confirmButton = {
                TextButton(
                    onClick = {
                        scope.launch {
                            container.libraryRepository.deleteCustomPlaylist(playlistId)
                            showDeleteConfirm = false
                            onBack()
                        }
                    }
                ) {
                    Text("删除", color = Color(0xFFE03E47))
                }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteConfirm = false }) {
                    Text("取消")
                }
            }
        )
    }
}
