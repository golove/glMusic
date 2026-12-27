package com.golove.glmusic.ui.screens.detail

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
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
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
import com.golove.glmusic.model.NCMArtist
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.ui.components.AlbumGridCard
import com.golove.glmusic.ui.components.AppPageBackground
import com.golove.glmusic.ui.components.ArtworkImage
import com.golove.glmusic.ui.components.CapsuleTabBar
import com.golove.glmusic.ui.components.EmptyOrErrorCard
import com.golove.glmusic.ui.components.FrostedCapsule
import com.golove.glmusic.ui.components.FrostedCard
import com.golove.glmusic.ui.components.SongRowItem
import com.golove.glmusic.ui.theme.LocalGlThemePalette
import kotlinx.coroutines.launch

@Composable
fun ArtistDetailScreen(
    artistId: Long,
    container: AppContainer,
    bottomPadding: Dp,
    onBack: () -> Unit,
    onOpenAlbum: (Long) -> Unit,
    onAddToPlaylist: (NCMSong) -> Unit
) {
    val palette = LocalGlThemePalette.current
    val scope = rememberCoroutineScope()
    val playerState by container.playerController.uiState.collectAsStateWithLifecycle()
    val favoriteIds by container.libraryRepository.favoriteSongIdsFlow.collectAsStateWithLifecycle(emptySet())
    val downloadedIds by container.libraryRepository.downloadedSongIds.collectAsStateWithLifecycle()
    val downloadingIds by container.libraryRepository.downloadingIds.collectAsStateWithLifecycle()

    var artist by remember(artistId) { mutableStateOf<NCMArtist?>(null) }
    var bio by remember(artistId) { mutableStateOf("") }
    var hotSongs by remember(artistId) { mutableStateOf<List<NCMSong>>(emptyList()) }
    var albums by remember(artistId) { mutableStateOf<List<NCMAlbum>>(emptyList()) }
    var albumsLoaded by remember(artistId) { mutableStateOf(false) }
    var hasMoreAlbums by remember(artistId) { mutableStateOf(false) }
    var selectedTab by remember(artistId) { mutableIntStateOf(0) }
    var isLoading by remember(artistId) { mutableStateOf(true) }
    var errorMsg by remember(artistId) { mutableStateOf<String?>(null) }
    var reloadNonce by remember(artistId) { mutableStateOf(0) }

    LaunchedEffect(artistId, reloadNonce) {
        isLoading = true
        errorMsg = null
        runCatching {
            container.ncmService.fetchArtistDetail(artistId)
        }.onSuccess { (fetchedArtist, briefDesc, songs) ->
            artist = fetchedArtist
            bio = briefDesc
            hotSongs = songs
        }.onFailure { err ->
            errorMsg = err.message ?: "加载歌手信息失败"
        }
        isLoading = false
    }

    LaunchedEffect(selectedTab, artistId) {
        if (selectedTab == 1 && !albumsLoaded) {
            runCatching {
                container.ncmService.fetchArtistAlbums(artistId, limit = 30, offset = 0)
            }.onSuccess { (fetchedAlbums, more) ->
                albums = fetchedAlbums
                hasMoreAlbums = more
                albumsLoaded = true
            }
        }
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
                    text = artist?.name ?: "歌手详情",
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
                errorMsg != null && artist == null -> {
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
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                        modifier = Modifier.fillMaxSize()
                    ) {
                        item(key = "header") {
                            val art = artist
                            FrostedCard(cornerRadius = 22.dp) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(16.dp),
                                    verticalArrangement = Arrangement.spacedBy(12.dp)
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(14.dp)
                                    ) {
                                        ArtworkImage(
                                            url = art?.avatarUrl,
                                            contentDescription = art?.name,
                                            modifier = Modifier.size(84.dp),
                                            cornerRadius = 42.dp,
                                            placeholderIcon = Icons.Rounded.Person
                                        )
                                        Column(
                                            modifier = Modifier.weight(1f),
                                            verticalArrangement = Arrangement.spacedBy(4.dp)
                                        ) {
                                            Text(
                                                text = art?.name ?: "歌手",
                                                color = palette.textPrimary,
                                                fontSize = 20.sp,
                                                fontWeight = FontWeight.Bold
                                            )
                                            if (!art?.aliasText.isNullOrBlank()) {
                                                Text(
                                                    text = art?.aliasText.orEmpty(),
                                                    color = palette.textSecondary,
                                                    fontSize = 12.5.sp,
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis
                                                )
                                            }
                                            if (art != null && (art.musicSize > 0 || art.albumSize > 0)) {
                                                Text(
                                                    text = "单曲 ${art.musicSize} · 专辑 ${art.albumSize}",
                                                    color = palette.textTertiary,
                                                    fontSize = 12.sp
                                                )
                                            }
                                        }
                                    }

                                    if (bio.isNotBlank()) {
                                        Text(
                                            text = bio,
                                            color = palette.textSecondary,
                                            fontSize = 12.5.sp,
                                            lineHeight = 18.sp,
                                            maxLines = 4,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }

                                    if (hotSongs.isNotEmpty()) {
                                        Button(
                                            onClick = { container.playerController.playQueue(hotSongs, 0) },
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
                                            Text("播放热门歌曲", fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold)
                                        }
                                    }
                                }
                            }
                        }

                        item(key = "toggle") {
                            CapsuleTabBar(
                                tabs = listOf("热门歌曲", "专辑"),
                                selectedIndex = selectedTab,
                                onSelect = { selectedTab = it },
                                modifier = Modifier.padding(vertical = 4.dp)
                            )
                        }

                        if (selectedTab == 0) {
                            itemsIndexed(
                                items = hotSongs,
                                key = { idx, song -> "hot-${song.id}-$idx" }
                            ) { index, song ->
                                SongRowItem(
                                    song = song,
                                    isPlaying = playerState.currentSong?.id == song.id,
                                    isFavorite = favoriteIds.contains(song.id),
                                    isDownloaded = downloadedIds.contains(song.onlineSongId ?: song.id),
                                    isDownloading = downloadingIds.contains(song.onlineSongId ?: song.id),
                                    indexNumber = index + 1,
                                    onClick = { container.playerController.playSong(song, queue = hotSongs) },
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
                                    onGoToAlbum = if (song.albumId > 0L) {
                                        { onOpenAlbum(song.albumId) }
                                    } else null
                                )
                            }
                        } else {
                            if (!albumsLoaded) {
                                item(key = "albumsLoading") {
                                    Box(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(24.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        CircularProgressIndicator(color = palette.accent)
                                    }
                                }
                            } else {
                                val rows = albums.chunked(2)
                                itemsIndexed(
                                    items = rows,
                                    key = { idx, row -> "alb-row-$idx-${row.first().id}" }
                                ) { _, row ->
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                                    ) {
                                        row.forEach { alb ->
                                            AlbumGridCard(
                                                album = alb,
                                                onClick = { onOpenAlbum(alb.id) },
                                                modifier = Modifier.weight(1f)
                                            )
                                        }
                                        if (row.size == 1) {
                                            Spacer(modifier = Modifier.weight(1f))
                                        }
                                    }
                                }

                                if (hasMoreAlbums) {
                                    item(key = "loadMoreAlbums") {
                                        Box(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .padding(vertical = 8.dp),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Button(
                                                onClick = {
                                                    scope.launch {
                                                        runCatching {
                                                            container.ncmService.fetchArtistAlbums(
                                                                artistId,
                                                                limit = 30,
                                                                offset = albums.size
                                                            )
                                                        }.onSuccess { (more, stillMore) ->
                                                            albums = (albums + more).distinctBy { it.id }
                                                            hasMoreAlbums = stillMore
                                                        }
                                                    }
                                                },
                                                shape = CircleShape,
                                                colors = ButtonDefaults.buttonColors(
                                                    containerColor = palette.surfaceFrostedStrong,
                                                    contentColor = palette.textPrimary
                                                )
                                            ) {
                                                Text("加载更多专辑")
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
}
