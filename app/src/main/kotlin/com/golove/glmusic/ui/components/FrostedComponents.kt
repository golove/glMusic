package com.golove.glmusic.ui.components

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccountCircle
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Album
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Equalizer
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Palette
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.automirrored.rounded.PlaylistAdd
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.SubcomposeAsyncImage
import coil.request.ImageRequest
import com.golove.glmusic.model.AccountProfile
import com.golove.glmusic.model.NCMAlbum
import com.golove.glmusic.model.NCMFormatters
import com.golove.glmusic.model.NCMPlaylist
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.ui.theme.GlMusicTheme
import com.golove.glmusic.ui.theme.GlThemeId
import com.golove.glmusic.ui.theme.GlThemePalette
import com.golove.glmusic.ui.theme.LocalGlThemePalette

@Composable
fun AppPageBackground(
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit
) {
    val palette = LocalGlThemePalette.current
    val glowAlphaPrimary = if (palette.isDark) 0.22f else 0.24f
    val glowAlphaSecondary = if (palette.isDark) 0.18f else 0.20f

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(Brush.verticalGradient(palette.backgroundStops))
            .drawBehind {
                val w = size.width
                val h = size.height
                // 4 ambient radial glows
                drawCircle(
                    brush = Brush.radialGradient(
                        colors = listOf(
                            palette.accent.copy(alpha = glowAlphaPrimary),
                            Color.Transparent
                        ),
                        center = Offset(w * 0.12f, h * 0.08f),
                        radius = w * 0.72f
                    ),
                    center = Offset(w * 0.12f, h * 0.08f),
                    radius = w * 0.72f
                )
                drawCircle(
                    brush = Brush.radialGradient(
                        colors = listOf(
                            palette.secondaryGlow.copy(alpha = glowAlphaSecondary),
                            Color.Transparent
                        ),
                        center = Offset(w * 0.88f, h * 0.14f),
                        radius = w * 0.68f
                    ),
                    center = Offset(w * 0.88f, h * 0.14f),
                    radius = w * 0.68f
                )
                drawCircle(
                    brush = Brush.radialGradient(
                        colors = listOf(
                            palette.accent.copy(alpha = glowAlphaPrimary * 0.65f),
                            Color.Transparent
                        ),
                        center = Offset(w * 0.82f, h * 0.56f),
                        radius = w * 0.65f
                    ),
                    center = Offset(w * 0.82f, h * 0.56f),
                    radius = w * 0.65f
                )
                drawCircle(
                    brush = Brush.radialGradient(
                        colors = listOf(
                            palette.secondaryGlow.copy(alpha = glowAlphaSecondary * 0.75f),
                            Color.Transparent
                        ),
                        center = Offset(w * 0.18f, h * 0.86f),
                        radius = w * 0.74f
                    ),
                    center = Offset(w * 0.18f, h * 0.86f),
                    radius = w * 0.74f
                )
            },
        content = content
    )
}

@Composable
fun FrostedCard(
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 20.dp,
    backgroundColor: Color = LocalGlThemePalette.current.surfaceFrosted,
    borderColor: Color = LocalGlThemePalette.current.surfaceBorder,
    onClick: (() -> Unit)? = null,
    content: @Composable BoxScope.() -> Unit
) {
    val shape = RoundedCornerShape(cornerRadius)
    val baseModifier = modifier
        .clip(shape)
        .background(backgroundColor, shape)
        .border(0.8.dp, borderColor, shape)
        .let { m -> if (onClick != null) m.clickable(onClick = onClick) else m }

    Box(modifier = baseModifier, content = content)
}

@Composable
fun FrostedCapsule(
    modifier: Modifier = Modifier,
    backgroundColor: Color = LocalGlThemePalette.current.surfaceFrosted,
    borderColor: Color = LocalGlThemePalette.current.surfaceBorder,
    onClick: (() -> Unit)? = null,
    content: @Composable BoxScope.() -> Unit
) {
    val baseModifier = modifier
        .clip(CircleShape)
        .background(backgroundColor, CircleShape)
        .border(0.8.dp, borderColor, CircleShape)
        .let { m -> if (onClick != null) m.clickable(onClick = onClick) else m }

    Box(modifier = baseModifier, content = content)
}

@Composable
fun CapsuleTabBar(
    tabs: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = LocalGlThemePalette.current
    if (tabs.isEmpty()) return
    val clampedIndex = selectedIndex.coerceIn(0, tabs.lastIndex)

    FrostedCapsule(
        modifier = modifier
            .fillMaxWidth()
            .height(44.dp),
        backgroundColor = palette.surfaceFrosted
    ) {
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .padding(4.dp)
        ) {
            val tabWidth = maxWidth / tabs.size
            val indicatorOffset by animateDpAsState(
                targetValue = tabWidth * clampedIndex,
                animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
                label = "capsuleTabOffset"
            )

            Box(
                modifier = Modifier
                    .offset(x = indicatorOffset)
                    .width(tabWidth)
                    .fillMaxHeight()
                    .clip(CircleShape)
                    .background(
                        Brush.horizontalGradient(palette.previewGradient),
                        CircleShape
                    )
            )

            Row(modifier = Modifier.fillMaxSize()) {
                tabs.forEachIndexed { index, title ->
                    val selected = index == clampedIndex
                    val textColor by animateColorAsState(
                        targetValue = if (selected) Color.White else palette.textSecondary,
                        label = "capsuleTabText"
                    )
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .clip(CircleShape)
                            .clickable(
                                interactionSource = remember { MutableInteractionSource() },
                                indication = null
                            ) { onSelect(index) },
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = title,
                            color = textColor,
                            fontSize = 13.5.sp,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun FloatingTopHeader(
    title: String,
    palette: GlThemePalette,
    accountProfile: AccountProfile?,
    onOpenThemePicker: () -> Unit,
    onOpenAccount: () -> Unit,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        FrostedCapsule(
            onClick = onOpenThemePicker,
            backgroundColor = palette.surfaceFrostedStrong
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 11.dp, vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(14.dp)
                        .clip(CircleShape)
                        .background(Brush.linearGradient(palette.previewGradient))
                )
                Icon(
                    imageVector = Icons.Rounded.Palette,
                    contentDescription = "主题与外观",
                    tint = palette.textPrimary,
                    modifier = Modifier.size(17.dp)
                )
            }
        }

        Text(
            text = title,
            color = palette.textPrimary,
            fontSize = 18.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 10.dp)
        )

        FrostedCapsule(
            onClick = onOpenAccount,
            backgroundColor = palette.surfaceFrostedStrong
        ) {
            Row(
                modifier = Modifier.padding(
                    start = if (accountProfile != null) 4.dp else 10.dp,
                    end = 10.dp,
                    top = if (accountProfile != null) 4.dp else 7.dp,
                    bottom = if (accountProfile != null) 4.dp else 7.dp
                ),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                if (accountProfile != null) {
                    ArtworkImage(
                        url = accountProfile.avatarUrl,
                        contentDescription = accountProfile.nickname,
                        modifier = Modifier.size(24.dp),
                        cornerRadius = 12.dp,
                        placeholderIcon = Icons.Rounded.AccountCircle
                    )
                    if (accountProfile.isVIP) {
                        Box(
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(
                                    Brush.horizontalGradient(
                                        listOf(Color(0xFFFF5E62), Color(0xFFFF9966))
                                    )
                                )
                                .padding(horizontal = 6.dp, vertical = 2.dp)
                        ) {
                            Text(
                                text = "VIP",
                                color = Color.White,
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold
                            )
                        }
                    } else {
                        Text(
                            text = accountProfile.nickname,
                            color = palette.textPrimary,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.width(48.dp)
                        )
                    }
                } else {
                    Icon(
                        imageVector = Icons.Rounded.AccountCircle,
                        contentDescription = "账号与音源",
                        tint = palette.textPrimary,
                        modifier = Modifier.size(18.dp)
                    )
                    Text(
                        text = "登录",
                        color = palette.textPrimary,
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }
    }
}

@Composable
fun ArtworkImage(
    url: String?,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 12.dp,
    placeholderIcon: ImageVector = Icons.Rounded.MusicNote
) {
    val palette = LocalGlThemePalette.current
    val shape = RoundedCornerShape(cornerRadius)
    val context = LocalContext.current

    if (url.isNullOrBlank()) {
        Box(
            modifier = modifier
                .clip(shape)
                .background(palette.accentSoft),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = placeholderIcon,
                contentDescription = contentDescription,
                tint = palette.accent.copy(alpha = 0.75f),
                modifier = Modifier.size(24.dp)
            )
        }
    } else {
        SubcomposeAsyncImage(
            model = ImageRequest.Builder(context)
                .data(url)
                .crossfade(true)
                .build(),
            contentDescription = contentDescription,
            contentScale = ContentScale.Crop,
            modifier = modifier.clip(shape),
            loading = {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(palette.chipBackground),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = placeholderIcon,
                        contentDescription = null,
                        tint = palette.textTertiary.copy(alpha = 0.5f),
                        modifier = Modifier.size(20.dp)
                    )
                }
            },
            error = {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(palette.accentSoft),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = placeholderIcon,
                        contentDescription = contentDescription,
                        tint = palette.accent.copy(alpha = 0.75f),
                        modifier = Modifier.size(22.dp)
                    )
                }
            }
        )
    }
}

@Composable
fun SongRowItem(
    song: NCMSong,
    isPlaying: Boolean,
    isFavorite: Boolean = false,
    isDownloaded: Boolean = false,
    isDownloading: Boolean = false,
    indexNumber: Int? = null,
    onClick: () -> Unit,
    onToggleFavorite: (() -> Unit)? = null,
    onAddToPlaylist: (() -> Unit)? = null,
    onDownload: (() -> Unit)? = null,
    onDeleteDownload: (() -> Unit)? = null,
    onRemoveFromPlaylist: (() -> Unit)? = null,
    onGoToArtist: (() -> Unit)? = null,
    onGoToAlbum: (() -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    val palette = LocalGlThemePalette.current
    var menuExpanded by remember { mutableStateOf(false) }

    val subtitle = buildString {
        append(song.artistsText.ifBlank { "未知歌手" })
        if (song.albumName.isNotBlank()) {
            append(" · ")
            append(song.albumName)
        }
    }

    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(if (isPlaying) palette.accentSoft else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (indexNumber != null) {
            Box(
                modifier = Modifier.width(28.dp),
                contentAlignment = Alignment.Center
            ) {
                if (isPlaying) {
                    Icon(
                        imageVector = Icons.Rounded.Equalizer,
                        contentDescription = "正在播放",
                        tint = palette.accent,
                        modifier = Modifier.size(18.dp)
                    )
                } else {
                    Text(
                        text = indexNumber.toString(),
                        color = palette.textTertiary,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
            Spacer(modifier = Modifier.width(4.dp))
        }

        Box(modifier = Modifier.size(48.dp)) {
            ArtworkImage(
                url = song.coverUrl,
                contentDescription = song.name,
                modifier = Modifier.fillMaxSize(),
                cornerRadius = 10.dp
            )
            if (indexNumber == null && isPlaying) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .clip(RoundedCornerShape(10.dp))
                        .background(Color.Black.copy(alpha = 0.42f)),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Equalizer,
                        contentDescription = "正在播放",
                        tint = Color.White,
                        modifier = Modifier.size(20.dp)
                    )
                }
            }
        }

        Spacer(modifier = Modifier.width(12.dp))

        Column(modifier = Modifier.weight(1f)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                Text(
                    text = song.name,
                    color = if (isPlaying) palette.accent else palette.textPrimary,
                    fontSize = 15.sp,
                    fontWeight = if (isPlaying) FontWeight.SemiBold else FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                if (song.isVIPOnly) {
                    BadgeTag(
                        text = "VIP",
                        background = Color(0xFFFF5E62).copy(alpha = 0.14f),
                        contentColor = Color(0xFFE03E47)
                    )
                }
                if (song.isLocal) {
                    BadgeTag(
                        text = "本地",
                        background = palette.accentSoft,
                        contentColor = palette.accent
                    )
                } else if (isDownloaded) {
                    BadgeTag(
                        text = "已下载",
                        background = palette.accentSoft,
                        contentColor = palette.accent
                    )
                }
            }
            Spacer(modifier = Modifier.height(2.dp))
            Text(
                text = subtitle,
                color = palette.textSecondary,
                fontSize = 12.5.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }

        if (isDownloading) {
            CircularProgressIndicator(
                modifier = Modifier
                    .padding(horizontal = 8.dp)
                    .size(18.dp),
                strokeWidth = 2.dp,
                color = palette.accent
            )
        } else if (onToggleFavorite != null) {
            IconButton(
                onClick = onToggleFavorite,
                modifier = Modifier.size(34.dp)
            ) {
                Icon(
                    imageVector = if (isFavorite) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                    contentDescription = if (isFavorite) "取消喜欢" else "喜欢",
                    tint = if (isFavorite) Color(0xFFFA2D48) else palette.textTertiary,
                    modifier = Modifier.size(19.dp)
                )
            }
        }

        val hasMenu = onAddToPlaylist != null ||
            (onDownload != null && !song.isLocal && !isDownloaded) ||
            (onDeleteDownload != null && isDownloaded) ||
            onRemoveFromPlaylist != null ||
            (onGoToArtist != null && (song.primaryArtistId ?: 0L) > 0L) ||
            (onGoToAlbum != null && song.albumId > 0L)

        if (hasMenu) {
            Box {
                IconButton(
                    onClick = { menuExpanded = true },
                    modifier = Modifier.size(34.dp)
                ) {
                    Icon(
                        imageVector = Icons.Rounded.MoreVert,
                        contentDescription = "更多操作",
                        tint = palette.textTertiary,
                        modifier = Modifier.size(19.dp)
                    )
                }
                DropdownMenu(
                    expanded = menuExpanded,
                    onDismissRequest = { menuExpanded = false }
                ) {
                    DropdownMenuItem(
                        text = { Text("立即播放") },
                        leadingIcon = { Icon(Icons.Rounded.PlayArrow, null) },
                        onClick = {
                            menuExpanded = false
                            onClick()
                        }
                    )
                    if (onAddToPlaylist != null) {
                        DropdownMenuItem(
                            text = { Text("添加到歌单") },
                            leadingIcon = { Icon(Icons.AutoMirrored.Rounded.PlaylistAdd, null) },
                            onClick = {
                                menuExpanded = false
                                onAddToPlaylist()
                            }
                        )
                    }
                    if (onDownload != null && !song.isLocal && !isDownloaded) {
                        DropdownMenuItem(
                            text = { Text("下载到本地") },
                            leadingIcon = { Icon(Icons.Rounded.Download, null) },
                            onClick = {
                                menuExpanded = false
                                onDownload()
                            }
                        )
                    }
                    if (onDeleteDownload != null && isDownloaded) {
                        DropdownMenuItem(
                            text = { Text("删除本地下载") },
                            leadingIcon = { Icon(Icons.Rounded.CheckCircle, null) },
                            onClick = {
                                menuExpanded = false
                                onDeleteDownload()
                            }
                        )
                    }
                    if (onGoToArtist != null && (song.primaryArtistId ?: 0L) > 0L) {
                        DropdownMenuItem(
                            text = { Text("查看歌手") },
                            leadingIcon = { Icon(Icons.Rounded.Person, null) },
                            onClick = {
                                menuExpanded = false
                                onGoToArtist()
                            }
                        )
                    }
                    if (onGoToAlbum != null && song.albumId > 0L) {
                        DropdownMenuItem(
                            text = { Text("查看专辑") },
                            leadingIcon = { Icon(Icons.Rounded.Album, null) },
                            onClick = {
                                menuExpanded = false
                                onGoToAlbum()
                            }
                        )
                    }
                    if (onRemoveFromPlaylist != null) {
                        DropdownMenuItem(
                            text = { Text("从歌单移除") },
                            leadingIcon = { Icon(Icons.Rounded.DeleteOutline, null) },
                            onClick = {
                                menuExpanded = false
                                onRemoveFromPlaylist()
                            }
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun BadgeTag(
    text: String,
    background: Color,
    contentColor: Color,
    modifier: Modifier = Modifier
) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(5.dp))
            .background(background)
            .padding(horizontal = 5.dp, vertical = 1.5.dp)
    ) {
        Text(
            text = text,
            color = contentColor,
            fontSize = 9.5.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1
        )
    }
}

@Composable
fun PlaylistGridCard(
    playlist: NCMPlaylist,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = LocalGlThemePalette.current
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(1f)
        ) {
            ArtworkImage(
                url = playlist.coverUrl,
                contentDescription = playlist.name,
                modifier = Modifier.fillMaxSize(),
                cornerRadius = 16.dp
            )
            if (playlist.playCount > 0L) {
                Box(
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(6.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.48f))
                        .padding(horizontal = 7.dp, vertical = 3.dp)
                ) {
                    Text(
                        text = NCMFormatters.formatCount(playlist.playCount),
                        color = Color.White,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }
        Spacer(modifier = Modifier.height(7.dp))
        Text(
            text = playlist.name,
            color = palette.textPrimary,
            fontSize = 13.sp,
            fontWeight = FontWeight.Medium,
            lineHeight = 17.sp,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
fun AlbumGridCard(
    album: NCMAlbum,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = LocalGlThemePalette.current
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
    ) {
        ArtworkImage(
            url = album.coverUrl,
            contentDescription = album.name,
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(1f),
            cornerRadius = 16.dp,
            placeholderIcon = Icons.Rounded.Album
        )
        Spacer(modifier = Modifier.height(7.dp))
        Text(
            text = album.name,
            color = palette.textPrimary,
            fontSize = 13.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        if (album.artistName.isNotBlank()) {
            Text(
                text = album.artistName,
                color = palette.textSecondary,
                fontSize = 11.5.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
fun SectionTitle(
    title: String,
    subtitle: String? = null,
    modifier: Modifier = Modifier
) {
    val palette = LocalGlThemePalette.current
    Row(
        modifier = modifier.fillMaxWidth(),
        verticalAlignment = Alignment.Bottom,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(
            text = title,
            color = palette.textPrimary,
            fontSize = 18.sp,
            fontWeight = FontWeight.Bold
        )
        if (!subtitle.isNullOrBlank()) {
            Text(
                text = subtitle,
                color = palette.textSecondary,
                fontSize = 12.sp
            )
        }
    }
}

@Composable
fun EmptyOrErrorCard(
    message: String,
    icon: ImageVector = Icons.Rounded.MusicNote,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    val palette = LocalGlThemePalette.current
    FrostedCard(
        modifier = modifier.fillMaxWidth(),
        cornerRadius = 20.dp
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 24.dp, vertical = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = palette.accent.copy(alpha = 0.8f),
                modifier = Modifier.size(36.dp)
            )
            Text(
                text = message,
                color = palette.textSecondary,
                fontSize = 14.sp,
                textAlign = TextAlign.Center
            )
            if (actionLabel != null && onAction != null) {
                Button(
                    onClick = onAction,
                    shape = CircleShape,
                    colors = ButtonDefaults.buttonColors(
                        containerColor = palette.accent,
                        contentColor = Color.White
                    )
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Refresh,
                        contentDescription = null,
                        modifier = Modifier.size(16.dp)
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    Text(text = actionLabel, fontSize = 13.sp)
                }
            }
        }
    }
}

@Preview(showBackground = true)
@Composable
fun DiscoverHeaderPreview() {
    GlMusicTheme(themeId = GlThemeId.OCEAN_MINT.id, appearanceMode = "light") {
        AppPageBackground(modifier = Modifier.height(150.dp)) {
            Column(modifier = Modifier.fillMaxWidth()) {
                FloatingTopHeader(
                    title = "让好音乐，发生。",
                    palette = LocalGlThemePalette.current,
                    accountProfile = AccountProfile(
                        userId = 1001L,
                        nickname = "听歌达人",
                        avatarUrlString = "",
                        vipType = 11
                    ),
                    onOpenThemePicker = {},
                    onOpenAccount = {}
                )
                CapsuleTabBar(
                    tabs = listOf("为你推荐", "新歌", "歌单", "排行榜"),
                    selectedIndex = 0,
                    onSelect = {},
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp)
                )
            }
        }
    }
}
