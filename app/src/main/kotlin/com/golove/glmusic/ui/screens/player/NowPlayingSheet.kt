package com.golove.glmusic.ui.screens.player

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.Lyrics
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.automirrored.rounded.PlaylistAdd
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.RepeatOne
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import coil.request.ImageRequest
import com.golove.glmusic.model.LyricLine
import com.golove.glmusic.model.NCMFormatters
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.model.PlaybackMode
import com.golove.glmusic.model.SoundQuality
import com.golove.glmusic.player.PlayerUiState
import com.golove.glmusic.ui.components.ArtworkImage
import com.golove.glmusic.ui.theme.LocalGlThemePalette
import kotlin.math.abs

@Composable
fun NowPlayingSheet(
    playerState: PlayerUiState,
    isFavorite: Boolean,
    isDownloaded: Boolean,
    isDownloading: Boolean,
    onClose: () -> Unit,
    onTogglePlayPause: () -> Unit,
    onPlayPrevious: () -> Unit,
    onPlayNext: () -> Unit,
    onSeekTo: (Double) -> Unit,
    onCyclePlaybackMode: () -> Unit,
    onSelectQuality: (SoundQuality) -> Unit,
    onToggleFavorite: () -> Unit,
    onDownload: () -> Unit,
    onOpenAddToPlaylist: () -> Unit,
    onOpenQueue: () -> Unit,
    onOpenArtist: (Long) -> Unit,
    onOpenAlbum: (Long) -> Unit,
    onOpenSourceSettings: () -> Unit
) {
    val song = playerState.currentSong ?: return
    val palette = LocalGlThemePalette.current
    var showFullLyrics by remember { mutableStateOf(false) }
    var qualityMenuExpanded by remember { mutableStateOf(false) }

    // Smooth 60fps time interpolation while playing so YRC karaoke sweep is fluid
    var smoothTimeSec by remember(song.id) { mutableStateOf(playerState.currentTimeSec) }
    LaunchedEffect(playerState.currentTimeSec, playerState.isPlaying, song.id) {
        smoothTimeSec = playerState.currentTimeSec
        if (playerState.isPlaying) {
            val startNanos = System.nanoTime()
            val baseTime = playerState.currentTimeSec
            while (true) {
                withFrameNanos { frameNanos ->
                    val elapsed = (frameNanos - startNanos) / 1_000_000_000.0
                    val maxDur = playerState.durationSec.takeIf { it > 0.0 } ?: Double.MAX_VALUE
                    smoothTimeSec = (baseTime + elapsed).coerceAtMost(maxDur)
                }
            }
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFF171721))
    ) {
        // Blurred tinted cover backdrop + radial glow
        val artworkUrl = song.artworkLargeUrl ?: song.coverUrl
        if (!artworkUrl.isNullOrBlank()) {
            AsyncImage(
                model = ImageRequest.Builder(LocalContext.current)
                    .data(artworkUrl)
                    .crossfade(true)
                    .build(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxSize()
                    .alpha(0.32f)
                    .blur(60.dp)
            )
        }
        Box(
            modifier = Modifier
                .fillMaxSize()
                .drawBehind {
                    drawRect(
                        Brush.verticalGradient(
                            colors = listOf(
                                Color(0xFF171721).copy(alpha = 0.55f),
                                Color(0xFF171721).copy(alpha = 0.80f),
                                Color(0xFF12121A).copy(alpha = 0.94f)
                            )
                        )
                    )
                    drawCircle(
                        brush = Brush.radialGradient(
                            colors = listOf(
                                palette.accent.copy(alpha = 0.28f),
                                Color.Transparent
                            ),
                            center = Offset(size.width * 0.5f, size.height * 0.28f),
                            radius = size.width * 0.85f
                        ),
                        center = Offset(size.width * 0.5f, size.height * 0.28f),
                        radius = size.width * 0.85f
                    )
                }
        )

        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(horizontal = 22.dp)
        ) {
            // Drag handle + Top Bar
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 8.dp),
                contentAlignment = Alignment.Center
            ) {
                Box(
                    modifier = Modifier
                        .width(38.dp)
                        .height(4.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.26f))
                )
            }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 6.dp, bottom = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                IconButton(
                    onClick = onClose,
                    modifier = Modifier
                        .size(38.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.10f))
                ) {
                    Icon(
                        imageVector = Icons.Rounded.KeyboardArrowDown,
                        contentDescription = "关闭播放器",
                        tint = Color.White,
                        modifier = Modifier.size(24.dp)
                    )
                }

                // Artwork <-> Lyrics Page Toggle Pill
                Row(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.10f))
                        .border(0.8.dp, Color.White.copy(alpha = 0.16f), CircleShape)
                        .padding(3.dp),
                    horizontalArrangement = Arrangement.spacedBy(2.dp)
                ) {
                    PageTogglePill(
                        label = "封面",
                        selected = !showFullLyrics,
                        onClick = { showFullLyrics = false }
                    )
                    PageTogglePill(
                        label = "歌词",
                        selected = showFullLyrics,
                        onClick = { showFullLyrics = true }
                    )
                }

                // Sound Quality Pill
                Box {
                    val qualityLabel = if (playerState.isLocalSource) {
                        "本地音频"
                    } else {
                        playerState.soundQuality.label
                    }
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Color.White.copy(alpha = 0.12f))
                            .border(0.8.dp, Color.White.copy(alpha = 0.18f), CircleShape)
                            .clickable(enabled = !playerState.isLocalSource) {
                                qualityMenuExpanded = true
                            }
                            .padding(horizontal = 12.dp, vertical = 7.dp)
                    ) {
                        Text(
                            text = qualityLabel,
                            color = Color.White,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                    DropdownMenu(
                        expanded = qualityMenuExpanded,
                        onDismissRequest = { qualityMenuExpanded = false }
                    ) {
                        SoundQuality.entries.forEach { quality ->
                            DropdownMenuItem(
                                text = {
                                    Text(
                                        text = if (quality == playerState.soundQuality) {
                                            "${quality.label} ✓"
                                        } else {
                                            quality.label
                                        }
                                    )
                                },
                                onClick = {
                                    qualityMenuExpanded = false
                                    onSelectQuality(quality)
                                }
                            )
                        }
                    }
                }
            }

            AnimatedContent(
                targetState = showFullLyrics,
                transitionSpec = { fadeIn() togetherWith fadeOut() },
                modifier = Modifier.weight(1f),
                label = "nowPlayingPage"
            ) { lyricsPage ->
                if (!lyricsPage) {
                    ArtworkPlayerPage(
                        song = song,
                        playerState = playerState,
                        smoothTimeSec = smoothTimeSec,
                        isFavorite = isFavorite,
                        isDownloaded = isDownloaded,
                        isDownloading = isDownloading,
                        onSwitchToLyrics = { showFullLyrics = true },
                        onToggleFavorite = onToggleFavorite,
                        onDownload = onDownload,
                        onOpenAddToPlaylist = onOpenAddToPlaylist,
                        onSeekTo = onSeekTo,
                        onCyclePlaybackMode = onCyclePlaybackMode,
                        onPlayPrevious = onPlayPrevious,
                        onTogglePlayPause = onTogglePlayPause,
                        onPlayNext = onPlayNext,
                        onOpenQueue = onOpenQueue,
                        onOpenArtist = onOpenArtist,
                        onOpenAlbum = onOpenAlbum,
                        onOpenSourceSettings = onOpenSourceSettings
                    )
                } else {
                    FullLyricsPage(
                        song = song,
                        playerState = playerState,
                        smoothTimeSec = smoothTimeSec,
                        onSeekTo = onSeekTo,
                        onSwitchToArtwork = { showFullLyrics = false },
                        onPlayPrevious = onPlayPrevious,
                        onTogglePlayPause = onTogglePlayPause,
                        onPlayNext = onPlayNext,
                        onOpenQueue = onOpenQueue
                    )
                }
            }
        }
    }
}

@Composable
private fun PageTogglePill(
    label: String,
    selected: Boolean,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .clip(CircleShape)
            .background(if (selected) Color.White.copy(alpha = 0.22f) else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 5.dp)
    ) {
        Text(
            text = label,
            color = if (selected) Color.White else Color.White.copy(alpha = 0.6f),
            fontSize = 12.5.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
        )
    }
}

@Composable
private fun ArtworkPlayerPage(
    song: NCMSong,
    playerState: PlayerUiState,
    smoothTimeSec: Double,
    isFavorite: Boolean,
    isDownloaded: Boolean,
    isDownloading: Boolean,
    onSwitchToLyrics: () -> Unit,
    onToggleFavorite: () -> Unit,
    onDownload: () -> Unit,
    onOpenAddToPlaylist: () -> Unit,
    onSeekTo: (Double) -> Unit,
    onCyclePlaybackMode: () -> Unit,
    onPlayPrevious: () -> Unit,
    onTogglePlayPause: () -> Unit,
    onPlayNext: () -> Unit,
    onOpenQueue: () -> Unit,
    onOpenArtist: (Long) -> Unit,
    onOpenAlbum: (Long) -> Unit,
    onOpenSourceSettings: () -> Unit
) {
    val palette = LocalGlThemePalette.current
    val coverScale by animateFloatAsState(
        targetValue = if (playerState.isPlaying) 1.0f else 0.92f,
        animationSpec = spring(stiffness = Spring.StiffnessLow),
        label = "coverScale"
    )

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(bottom = 14.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Spacer(modifier = Modifier.weight(0.3f))

        // Animated square cover art
        Box(
            modifier = Modifier
                .fillMaxWidth(0.76f)
                .aspectRatio(1f)
                .scale(coverScale)
                .clip(RoundedCornerShape(20.dp))
                .clickable(onClick = onSwitchToLyrics)
        ) {
            ArtworkImage(
                url = song.artworkLargeUrl ?: song.coverUrl,
                contentDescription = song.name,
                modifier = Modifier.fillMaxSize(),
                cornerRadius = 20.dp
            )
        }

        Spacer(modifier = Modifier.height(18.dp))

        // Title + Artist + Source badge
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = song.name,
                    color = Color.White,
                    fontSize = 21.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Spacer(modifier = Modifier.height(3.dp))
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    val artistId = song.primaryArtistId
                    Text(
                        text = song.artistsText,
                        color = Color.White.copy(alpha = 0.72f),
                        fontSize = 14.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier
                            .weight(1f, fill = false)
                            .let { m ->
                                if (artistId != null && artistId > 0L) {
                                    m.clickable { onOpenArtist(artistId) }
                                } else {
                                    m
                                }
                            }
                    )
                    if (!playerState.playSourceLabel.isNullOrBlank()) {
                        val badgeColor = when {
                            playerState.isFreeTrial -> Color(0xFFFF9F43)
                            playerState.isUnblocked -> palette.accent
                            else -> Color.White.copy(alpha = 0.2f)
                        }
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .background(badgeColor.copy(alpha = 0.22f))
                                .padding(horizontal = 7.dp, vertical = 2.dp)
                        ) {
                            Text(
                                text = playerState.playSourceLabel,
                                color = if (playerState.isFreeTrial) Color(0xFFFFB76B) else Color.White,
                                fontSize = 10.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1
                            )
                        }
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(14.dp))

        // 3-line synced lyric preview
        val lyrics = playerState.lyrics
        val activeIdx = lyrics?.activeLineIndex(smoothTimeSec) ?: playerState.activeLyricIndex
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(Color.White.copy(alpha = 0.06f))
                .clickable(onClick = onSwitchToLyrics)
                .padding(horizontal = 14.dp, vertical = 10.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(3.dp)
        ) {
            if (lyrics == null || lyrics.lines.isEmpty()) {
                Text(
                    text = "暂无歌词 · 点击查看歌词页",
                    color = Color.White.copy(alpha = 0.45f),
                    fontSize = 13.sp
                )
            } else {
                val center = activeIdx ?: 0
                val previewIndices = listOf(center - 1, center, center + 1)
                previewIndices.forEach { idx ->
                    val line = lyrics.lines.getOrNull(idx)
                    val isActive = idx == activeIdx
                    Text(
                        text = line?.text ?: " ",
                        color = if (isActive) Color.White else Color.White.copy(alpha = 0.42f),
                        fontSize = if (isActive) 13.5.sp else 12.sp,
                        fontWeight = if (isActive) FontWeight.SemiBold else FontWeight.Normal,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = TextAlign.Center
                    )
                }
            }
        }

        Spacer(modifier = Modifier.weight(0.4f))

        // Action row: Favorite, Download, Add-to-Playlist
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onToggleFavorite) {
                Icon(
                    imageVector = if (isFavorite) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                    contentDescription = if (isFavorite) "取消喜欢" else "喜欢",
                    tint = if (isFavorite) Color(0xFFFF4663) else Color.White.copy(alpha = 0.85f),
                    modifier = Modifier.size(25.dp)
                )
            }

            IconButton(
                enabled = !song.isLocal && !isDownloaded && !isDownloading,
                onClick = onDownload
            ) {
                when {
                    isDownloading -> CircularProgressIndicator(
                        modifier = Modifier.size(20.dp),
                        color = Color.White,
                        strokeWidth = 2.dp
                    )
                    isDownloaded || song.isLocal -> Icon(
                        imageVector = Icons.Rounded.CheckCircle,
                        contentDescription = "已下载",
                        tint = palette.accent,
                        modifier = Modifier.size(25.dp)
                    )
                    else -> Icon(
                        imageVector = Icons.Rounded.Download,
                        contentDescription = "下载",
                        tint = Color.White.copy(alpha = 0.85f),
                        modifier = Modifier.size(25.dp)
                    )
                }
            }

            IconButton(onClick = onOpenAddToPlaylist) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.PlaylistAdd,
                    contentDescription = "添加到歌单",
                    tint = Color.White.copy(alpha = 0.85f),
                    modifier = Modifier.size(25.dp)
                )
            }
        }

        // Seekable Slider + timestamps
        var isDragging by remember { mutableStateOf(false) }
        var dragFraction by remember { mutableFloatStateOf(0f) }
        val duration = playerState.durationSec.coerceAtLeast(0.0)
        val liveFraction = if (duration > 0.0) (smoothTimeSec / duration).toFloat().coerceIn(0f, 1f) else 0f
        val displayedFraction = if (isDragging) dragFraction else liveFraction
        val displayedSec = if (isDragging) dragFraction * duration else smoothTimeSec

        Slider(
            value = displayedFraction,
            onValueChange = {
                isDragging = true
                dragFraction = it
            },
            onValueChangeFinished = {
                onSeekTo(dragFraction * duration)
                isDragging = false
            },
            colors = SliderDefaults.colors(
                thumbColor = Color.White,
                activeTrackColor = palette.accent,
                inactiveTrackColor = Color.White.copy(alpha = 0.22f)
            ),
            modifier = Modifier.fillMaxWidth()
        )
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(
                text = NCMFormatters.formatSeconds(displayedSec),
                color = Color.White.copy(alpha = 0.65f),
                fontSize = 11.5.sp
            )
            Text(
                text = NCMFormatters.formatSeconds(duration),
                color = Color.White.copy(alpha = 0.65f),
                fontSize = 11.5.sp
            )
        }

        Spacer(modifier = Modifier.height(8.dp))

        // Controls row
        val modeIcon = when (playerState.playbackMode) {
            PlaybackMode.REPEAT_ALL -> Icons.Rounded.Repeat
            PlaybackMode.REPEAT_ONE -> Icons.Rounded.RepeatOne
            PlaybackMode.SHUFFLE -> Icons.Rounded.Shuffle
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onCyclePlaybackMode) {
                Icon(
                    imageVector = modeIcon,
                    contentDescription = playerState.playbackMode.title,
                    tint = Color.White.copy(alpha = 0.85f),
                    modifier = Modifier.size(24.dp)
                )
            }

            IconButton(onClick = onPlayPrevious, modifier = Modifier.size(48.dp)) {
                Icon(
                    imageVector = Icons.Rounded.SkipPrevious,
                    contentDescription = "上一首",
                    tint = Color.White,
                    modifier = Modifier.size(34.dp)
                )
            }

            Box(
                modifier = Modifier
                    .size(64.dp)
                    .clip(CircleShape)
                    .background(Color.White)
                    .clickable(onClick = onTogglePlayPause),
                contentAlignment = Alignment.Center
            ) {
                if (playerState.isBuffering) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(24.dp),
                        color = Color(0xFF171721),
                        strokeWidth = 2.5.dp
                    )
                } else {
                    Icon(
                        imageVector = if (playerState.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                        contentDescription = if (playerState.isPlaying) "暂停" else "播放",
                        tint = Color(0xFF171721),
                        modifier = Modifier.size(34.dp)
                    )
                }
            }

            IconButton(onClick = onPlayNext, modifier = Modifier.size(48.dp)) {
                Icon(
                    imageVector = Icons.Rounded.SkipNext,
                    contentDescription = "下一首",
                    tint = Color.White,
                    modifier = Modifier.size(34.dp)
                )
            }

            IconButton(onClick = onOpenQueue) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.QueueMusic,
                    contentDescription = "播放列表",
                    tint = Color.White.copy(alpha = 0.85f),
                    modifier = Modifier.size(24.dp)
                )
            }
        }

        Spacer(modifier = Modifier.height(14.dp))

        // Quick chips
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically
        ) {
            val artistId = song.primaryArtistId
            if (artistId != null && artistId > 0L) {
                QuickNavChip(
                    icon = Icons.Rounded.Person,
                    label = "歌手",
                    onClick = { onOpenArtist(artistId) }
                )
                Spacer(modifier = Modifier.width(10.dp))
            }
            if (song.albumId > 0L) {
                QuickNavChip(
                    icon = Icons.Rounded.Album,
                    label = "专辑",
                    onClick = { onOpenAlbum(song.albumId) }
                )
                Spacer(modifier = Modifier.width(10.dp))
            }
            QuickNavChip(
                icon = Icons.Rounded.Tune,
                label = "音源设置",
                onClick = onOpenSourceSettings
            )
        }
    }
}

@Composable
private fun QuickNavChip(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.10f))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = Color.White.copy(alpha = 0.82f),
            modifier = Modifier.size(14.dp)
        )
        Text(
            text = label,
            color = Color.White.copy(alpha = 0.88f),
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium
        )
    }
}

@Composable
private fun FullLyricsPage(
    song: NCMSong,
    playerState: PlayerUiState,
    smoothTimeSec: Double,
    onSeekTo: (Double) -> Unit,
    onSwitchToArtwork: () -> Unit,
    onPlayPrevious: () -> Unit,
    onTogglePlayPause: () -> Unit,
    onPlayNext: () -> Unit,
    onOpenQueue: () -> Unit
) {
    val palette = LocalGlThemePalette.current
    val lyrics = playerState.lyrics
    val lines = lyrics?.lines.orEmpty()
    val activeIdx = lyrics?.activeLineIndex(smoothTimeSec) ?: playerState.activeLyricIndex
    val listState = rememberLazyListState()

    Column(modifier = Modifier.fillMaxSize()) {
        // Mini song header
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .clickable(onClick = onSwitchToArtwork)
                .padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            ArtworkImage(
                url = song.coverUrl,
                contentDescription = song.name,
                modifier = Modifier.size(44.dp),
                cornerRadius = 10.dp
            )
            Spacer(modifier = Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = song.name,
                    color = Color.White,
                    fontSize = 15.5.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = song.artistsText,
                    color = Color.White.copy(alpha = 0.65f),
                    fontSize = 12.5.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }

        // Synced Lyrics list
        BoxWithConstraints(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
        ) {
            val centerOffsetPx = with(LocalDensity.current) { (maxHeight * 0.35f).toPx().toInt() }

            LaunchedEffect(activeIdx) {
                if (activeIdx != null && activeIdx in lines.indices) {
                    runCatching {
                        listState.animateScrollToItem(
                            index = activeIdx,
                            scrollOffset = -centerOffsetPx
                        )
                    }
                }
            }

            if (lines.isEmpty()) {
                Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Lyrics,
                            contentDescription = null,
                            tint = Color.White.copy(alpha = 0.4f),
                            modifier = Modifier.size(36.dp)
                        )
                        Text(
                            text = "暂无歌词",
                            color = Color.White.copy(alpha = 0.55f),
                            fontSize = 15.sp
                        )
                    }
                }
            } else {
                LazyColumn(
                    state = listState,
                    contentPadding = PaddingValues(vertical = 84.dp),
                    verticalArrangement = Arrangement.spacedBy(18.dp),
                    modifier = Modifier.fillMaxSize()
                ) {
                    itemsIndexed(lines) { index, line ->
                        val isActive = index == activeIdx
                        val dist = if (activeIdx != null) abs(index - activeIdx) else 1
                        val lineAlpha = when {
                            isActive -> 1f
                            dist == 1 -> 0.58f
                            dist == 2 -> 0.38f
                            else -> 0.24f
                        }

                        LyricLineItem(
                            line = line,
                            isActive = isActive,
                            alpha = lineAlpha,
                            currentSec = smoothTimeSec,
                            accentColor = palette.accent,
                            onClick = {
                                line.timeSec?.let { t -> onSeekTo(t) }
                            }
                        )
                    }
                }
            }
        }

        // Bottom compact playback controls
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 12.dp),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onPlayPrevious) {
                Icon(
                    imageVector = Icons.Rounded.SkipPrevious,
                    contentDescription = "上一首",
                    tint = Color.White,
                    modifier = Modifier.size(28.dp)
                )
            }
            Box(
                modifier = Modifier
                    .size(52.dp)
                    .clip(CircleShape)
                    .background(Color.White)
                    .clickable(onClick = onTogglePlayPause),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = if (playerState.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                    contentDescription = if (playerState.isPlaying) "暂停" else "播放",
                    tint = Color(0xFF171721),
                    modifier = Modifier.size(28.dp)
                )
            }
            IconButton(onClick = onPlayNext) {
                Icon(
                    imageVector = Icons.Rounded.SkipNext,
                    contentDescription = "下一首",
                    tint = Color.White,
                    modifier = Modifier.size(28.dp)
                )
            }
            IconButton(onClick = onOpenQueue) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.QueueMusic,
                    contentDescription = "播放列表",
                    tint = Color.White.copy(alpha = 0.85f),
                    modifier = Modifier.size(24.dp)
                )
            }
        }
    }
}

@Composable
private fun LyricLineItem(
    line: LyricLine,
    isActive: Boolean,
    alpha: Float,
    currentSec: Double,
    accentColor: Color,
    onClick: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable(enabled = line.timeSec != null, onClick = onClick)
            .padding(horizontal = 6.dp, vertical = 4.dp)
    ) {
        val words = line.words
        if (isActive && !words.isNullOrEmpty()) {
            // YRC word-level karaoke sweep: progressive highlight + horizontal gradient brush sweep
            val sweepFraction = computeWordSweepFraction(line, currentSec)
            val wordAnnotated = buildAnnotatedString {
                words.forEach { word ->
                    val wordEnd = word.startSec + word.durationSec.coerceAtLeast(0.05)
                    val progress = when {
                        currentSec >= wordEnd -> 1f
                        currentSec <= word.startSec -> 0f
                        else -> ((currentSec - word.startSec) / word.durationSec.coerceAtLeast(0.05)).toFloat()
                    }.coerceIn(0f, 1f)

                    val wordColor = when {
                        progress >= 1f -> Color.White
                        progress <= 0f -> Color.White.copy(alpha = 0.40f)
                        else -> lerp(Color.White.copy(alpha = 0.45f), accentColor.copy(alpha = 0.95f), progress)
                    }
                    withStyle(
                        SpanStyle(
                            color = if (progress >= 0.98f) Color.White else wordColor,
                            fontWeight = FontWeight.Bold
                        )
                    ) {
                        append(word.text)
                    }
                }
            }

            // Use progressive horizontal gradient sweep across the active line when single-line/compact,
            // paired with per-word progress highlights for multi-line clarity.
            val edge = (sweepFraction + 0.04f).coerceIn(0.04f, 1f)
            val sweepBrush = Brush.horizontalGradient(
                0.0f to Color.White,
                sweepFraction.coerceIn(0f, 0.98f) to Color.White,
                edge to Color.White.copy(alpha = 0.42f),
                1.0f to Color.White.copy(alpha = 0.42f)
            )
            if (line.text.length <= 24) {
                Text(
                    text = line.text,
                    style = TextStyle(
                        brush = sweepBrush,
                        fontSize = 22.sp,
                        fontWeight = FontWeight.Bold,
                        lineHeight = 30.sp
                    )
                )
            } else {
                Text(
                    text = wordAnnotated,
                    fontSize = 22.sp,
                    fontWeight = FontWeight.Bold,
                    lineHeight = 30.sp
                )
            }
        } else {
            Text(
                text = line.text,
                color = Color.White.copy(alpha = alpha),
                fontSize = if (isActive) 22.sp else 18.sp,
                fontWeight = if (isActive) FontWeight.Bold else FontWeight.SemiBold,
                lineHeight = if (isActive) 30.sp else 25.sp
            )
        }

        if (!line.translation.isNullOrBlank()) {
            Spacer(modifier = Modifier.height(4.dp))
            Text(
                text = line.translation,
                color = Color.White.copy(alpha = (alpha * 0.78f).coerceAtLeast(0.22f)),
                fontSize = if (isActive) 14.5.sp else 13.sp,
                fontWeight = FontWeight.Normal,
                lineHeight = 20.sp
            )
        }
    }
}

private fun computeWordSweepFraction(line: LyricLine, currentSec: Double): Float {
    val words = line.words.orEmpty()
    if (words.isEmpty()) return 1f
    val totalChars = words.sumOf { it.text.length }.coerceAtLeast(1)
    var sungChars = 0f
    for (word in words) {
        val len = word.text.length.toFloat()
        val dur = word.durationSec.coerceAtLeast(0.05)
        when {
            currentSec >= word.startSec + dur -> sungChars += len
            currentSec > word.startSec -> {
                val frac = ((currentSec - word.startSec) / dur).toFloat().coerceIn(0f, 1f)
                sungChars += len * frac
            }
        }
    }
    return (sungChars / totalChars).coerceIn(0f, 1f)
}
