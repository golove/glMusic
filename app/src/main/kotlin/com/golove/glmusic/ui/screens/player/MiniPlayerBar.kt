package com.golove.glmusic.ui.screens.player

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.player.PlayerUiState
import com.golove.glmusic.ui.components.ArtworkImage
import com.golove.glmusic.ui.theme.GlMusicTheme
import com.golove.glmusic.ui.theme.GlThemeId
import com.golove.glmusic.ui.theme.LocalGlThemePalette

@Composable
fun MiniPlayerBar(
    playerState: PlayerUiState,
    onOpenNowPlaying: () -> Unit,
    onTogglePlayPause: () -> Unit,
    onPlayNext: () -> Unit,
    onOpenQueue: () -> Unit,
    modifier: Modifier = Modifier
) {
    val song = playerState.currentSong ?: return
    val palette = LocalGlThemePalette.current

    val progress = if (playerState.durationSec > 0.0) {
        (playerState.currentTimeSec / playerState.durationSec).toFloat().coerceIn(0f, 1f)
    } else {
        0f
    }

    val subtitleText = buildString {
        append(song.artistsText.ifBlank { "未知歌手" })
        val label = playerState.playSourceLabel
        if (!label.isNullOrBlank()) {
            append(" · ")
            append(label)
        }
    }

    val subtitleColor = when {
        playerState.isFreeTrial -> Color(0xFFE5821A)
        playerState.isUnblocked -> palette.accent
        else -> palette.textSecondary
    }

    Box(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(palette.surfaceFrostedStrong, RoundedCornerShape(22.dp))
            .border(0.8.dp, palette.surfaceBorder, RoundedCornerShape(22.dp))
            .clickable(onClick = onOpenNowPlaying)
    ) {
        Column(modifier = Modifier.fillMaxWidth()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 10.dp, end = 6.dp, top = 8.dp, bottom = 6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                ArtworkImage(
                    url = song.coverUrl,
                    contentDescription = song.name,
                    modifier = Modifier.size(40.dp),
                    cornerRadius = 11.dp
                )

                Spacer(modifier = Modifier.width(10.dp))

                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = song.name,
                        color = palette.textPrimary,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = subtitleText,
                        color = subtitleColor,
                        fontSize = 11.5.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp)
                ) {
                    IconButton(
                        onClick = onTogglePlayPause,
                        modifier = Modifier.size(38.dp)
                    ) {
                        if (playerState.isBuffering) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(18.dp),
                                strokeWidth = 2.dp,
                                color = palette.accent
                            )
                        } else {
                            Icon(
                                imageVector = if (playerState.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                                contentDescription = if (playerState.isPlaying) "暂停" else "播放",
                                tint = palette.textPrimary,
                                modifier = Modifier.size(24.dp)
                            )
                        }
                    }

                    IconButton(
                        onClick = onPlayNext,
                        modifier = Modifier.size(36.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.SkipNext,
                            contentDescription = "下一首",
                            tint = palette.textPrimary,
                            modifier = Modifier.size(22.dp)
                        )
                    }

                    IconButton(
                        onClick = onOpenQueue,
                        modifier = Modifier.size(36.dp)
                    ) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Rounded.QueueMusic,
                            contentDescription = "播放列表",
                            tint = palette.textSecondary,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }
            }

            // Thin 2.5dp accent progress bar at bottom
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp)
                    .height(2.5.dp)
                    .clip(CircleShape)
                    .background(palette.divider)
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth(progress)
                        .height(2.5.dp)
                        .clip(CircleShape)
                        .background(Brush.horizontalGradient(palette.previewGradient))
                )
            }
            Spacer(modifier = Modifier.height(2.dp))
        }
    }
}

@Preview(showBackground = true)
@Composable
fun MiniPlayerBarPreview() {
    GlMusicTheme(themeId = GlThemeId.CORAL.id, appearanceMode = "light") {
        Box(
            modifier = Modifier
                .background(Color(0xFFFEE7E9))
                .padding(16.dp)
        ) {
            MiniPlayerBar(
                playerState = PlayerUiState(
                    currentSong = NCMSong(
                        id = 1L,
                        name = "晴天",
                        artistsText = "周杰伦",
                        albumName = "叶惠美"
                    ),
                    isPlaying = true,
                    currentTimeSec = 95.0,
                    durationSec = 269.0,
                    playSourceLabel = "音源匹配 · 酷我",
                    isUnblocked = true
                ),
                onOpenNowPlaying = {},
                onTogglePlayPause = {},
                onPlayNext = {},
                onOpenQueue = {}
            )
        }
    }
}
