package com.golove.glmusic.widget

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.action.actionParametersOf
import androidx.glance.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.golove.glmusic.GlMusicApplication
import com.golove.glmusic.MainActivity
import com.golove.glmusic.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private val WidgetCardBackground = Color(0xFF181C24)
private val WidgetCardSurface = Color(0xFF222836)
private val WidgetPlaceholderSurface = Color(0xFF262D3D)
private val WidgetControlSurface = Color(0x26FFFFFF)
private val WidgetDividerColor = Color(0x1FFFFFFF)
private val WidgetRowSurface = Color(0x14FFFFFF)
private val WidgetAccent = Color(0xFFFF4663)
private val WidgetAccentTint = Color(0x2EFF4663)
private val WidgetAccentLightText = Color(0xFFFF98AA)
private val WidgetTextPrimary = Color(0xFFFFFFFF)
private val WidgetTextSecondary = Color(0xB8FFFFFF)
private val WidgetTextMuted = Color(0x88FFFFFF)

class GlMusicWidget : GlanceAppWidget() {

    override val sizeMode: SizeMode = SizeMode.Responsive(
        setOf(SMALL_SIZE, MEDIUM_SIZE, LARGE_SIZE)
    )

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val store = (context.applicationContext as GlMusicApplication).container.widgetStateStore
        val initialSnapshot = withContext(Dispatchers.IO) {
            store.ensureLoaded()
        }

        provideContent {
            val snapshot by store.snapshotFlow.collectAsState(initial = initialSnapshot)
            val coverBitmap = remember(snapshot.songId, snapshot.coverPath, snapshot.updatedAtMs) {
                store.loadCoverBitmap(snapshot.coverPath)
            }
            val size = LocalSize.current

            when {
                size.height >= 200.dp -> LargeMusicWidget(snapshot = snapshot, coverBitmap = coverBitmap)
                size.width >= 220.dp -> MediumMusicWidget(snapshot = snapshot, coverBitmap = coverBitmap)
                else -> SmallMusicWidget(snapshot = snapshot, coverBitmap = coverBitmap)
            }
        }
    }

    companion object {
        val SMALL_SIZE = DpSize(140.dp, 120.dp)
        val MEDIUM_SIZE = DpSize(250.dp, 120.dp)
        val LARGE_SIZE = DpSize(250.dp, 220.dp)
    }
}

@Composable
private fun SmallMusicWidget(
    snapshot: WidgetSnapshot,
    coverBitmap: Bitmap?
) {
    Box(
        modifier = GlanceModifier
            .fillMaxSize()
            .cornerRadius(22.dp)
            .background(ColorProvider(WidgetCardBackground))
            .padding(12.dp)
    ) {
        Column(
            modifier = GlanceModifier.fillMaxSize(),
            verticalAlignment = Alignment.Vertical.Top
        ) {
            Row(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .clickable(actionStartActivity<MainActivity>()),
                verticalAlignment = Alignment.Vertical.CenterVertically
            ) {
                WidgetCoverArt(
                    coverBitmap = coverBitmap,
                    size = 42.dp,
                    cornerRadius = 10.dp
                )
                Spacer(modifier = GlanceModifier.defaultWeight())
                Box(
                    modifier = GlanceModifier
                        .cornerRadius(10.dp)
                        .background(ColorProvider(WidgetAccentTint))
                        .padding(horizontal = 7.dp, vertical = 3.dp)
                ) {
                    Text(
                        text = if (snapshot.isPlaying) "播放中" else "glMusic",
                        style = TextStyle(
                            color = ColorProvider(WidgetAccentLightText),
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium
                        ),
                        maxLines = 1
                    )
                }
            }

            Spacer(modifier = GlanceModifier.defaultWeight())

            Column(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .clickable(actionStartActivity<MainActivity>())
            ) {
                Text(
                    text = snapshot.title,
                    style = TextStyle(
                        color = ColorProvider(WidgetTextPrimary),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Bold
                    ),
                    maxLines = 1
                )
                Spacer(modifier = GlanceModifier.height(2.dp))
                Text(
                    text = snapshot.artist,
                    style = TextStyle(
                        color = ColorProvider(WidgetTextSecondary),
                        fontSize = 11.sp
                    ),
                    maxLines = 1
                )
            }

            Spacer(modifier = GlanceModifier.height(8.dp))

            Row(
                modifier = GlanceModifier.fillMaxWidth(),
                verticalAlignment = Alignment.Vertical.CenterVertically
            ) {
                WidgetPlayPauseButton(
                    isPlaying = snapshot.isPlaying,
                    width = 48.dp,
                    height = 32.dp,
                    iconSize = 18.dp
                )
                Spacer(modifier = GlanceModifier.width(8.dp))
                WidgetIconButton(
                    iconRes = R.drawable.ic_widget_next,
                    contentDescription = "下一首",
                    size = 32.dp,
                    iconSize = 16.dp,
                    onClick = actionRunCallback<SkipNextAction>()
                )
            }
        }
    }
}

@Composable
private fun MediumMusicWidget(
    snapshot: WidgetSnapshot,
    coverBitmap: Bitmap?
) {
    Box(
        modifier = GlanceModifier
            .fillMaxSize()
            .cornerRadius(24.dp)
            .background(ColorProvider(WidgetCardBackground))
            .padding(14.dp)
    ) {
        MediumHeaderRow(
            snapshot = snapshot,
            coverBitmap = coverBitmap,
            modifier = GlanceModifier.fillMaxSize()
        )
    }
}

@Composable
private fun LargeMusicWidget(
    snapshot: WidgetSnapshot,
    coverBitmap: Bitmap?
) {
    Box(
        modifier = GlanceModifier
            .fillMaxSize()
            .cornerRadius(24.dp)
            .background(ColorProvider(WidgetCardBackground))
            .padding(14.dp)
    ) {
        Column(
            modifier = GlanceModifier.fillMaxSize(),
            verticalAlignment = Alignment.Vertical.Top
        ) {
            MediumHeaderRow(
                snapshot = snapshot,
                coverBitmap = coverBitmap,
                modifier = GlanceModifier.fillMaxWidth()
            )

            Spacer(modifier = GlanceModifier.height(10.dp))

            Box(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(ColorProvider(WidgetDividerColor))
            ) {}

            Spacer(modifier = GlanceModifier.height(8.dp))

            Text(
                text = "接下来播放",
                style = TextStyle(
                    color = ColorProvider(WidgetTextMuted),
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium
                ),
                maxLines = 1
            )

            Spacer(modifier = GlanceModifier.height(6.dp))

            val upcoming = snapshot.upNext.take(3)
            if (upcoming.isEmpty()) {
                Box(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight()
                        .cornerRadius(12.dp)
                        .background(ColorProvider(WidgetRowSurface))
                        .clickable(actionStartActivity<MainActivity>())
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                    contentAlignment = Alignment.CenterStart
                ) {
                    Text(
                        text = if (snapshot.songId == null) "点击打开 glMusic 选择歌曲" else "当前队列暂无更多待播歌曲",
                        style = TextStyle(
                            color = ColorProvider(WidgetTextSecondary),
                            fontSize = 12.sp
                        ),
                        maxLines = 1
                    )
                }
            } else {
                Column(modifier = GlanceModifier.fillMaxWidth()) {
                    upcoming.forEachIndexed { idx, item ->
                        if (idx > 0) {
                            Spacer(modifier = GlanceModifier.height(5.dp))
                        }
                        UpNextTrackRow(item = item, positionNumber = idx + 1)
                    }
                }
            }
        }
    }
}

@Composable
private fun MediumHeaderRow(
    snapshot: WidgetSnapshot,
    coverBitmap: Bitmap?,
    modifier: GlanceModifier = GlanceModifier
) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.Vertical.CenterVertically
    ) {
        Box(
            modifier = GlanceModifier.clickable(actionStartActivity<MainActivity>())
        ) {
            WidgetCoverArt(
                coverBitmap = coverBitmap,
                size = 64.dp,
                cornerRadius = 14.dp
            )
        }

        Spacer(modifier = GlanceModifier.width(12.dp))

        Column(
            modifier = GlanceModifier
                .defaultWeight()
                .clickable(actionStartActivity<MainActivity>()),
            verticalAlignment = Alignment.Vertical.CenterVertically
        ) {
            Text(
                text = snapshot.title,
                style = TextStyle(
                    color = ColorProvider(WidgetTextPrimary),
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold
                ),
                maxLines = 1
            )
            Spacer(modifier = GlanceModifier.height(2.dp))
            Text(
                text = snapshot.artist,
                style = TextStyle(
                    color = ColorProvider(WidgetTextSecondary),
                    fontSize = 12.sp
                ),
                maxLines = 1
            )
            val sourceLabel = snapshot.sourceLabel
            if (!sourceLabel.isNullOrBlank()) {
                Spacer(modifier = GlanceModifier.height(5.dp))
                Box(
                    modifier = GlanceModifier
                        .cornerRadius(8.dp)
                        .background(ColorProvider(WidgetAccentTint))
                        .padding(horizontal = 7.dp, vertical = 2.dp)
                ) {
                    Text(
                        text = sourceLabel,
                        style = TextStyle(
                            color = ColorProvider(WidgetAccentLightText),
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium
                        ),
                        maxLines = 1
                    )
                }
            }
        }

        Spacer(modifier = GlanceModifier.width(8.dp))

        Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
            WidgetIconButton(
                iconRes = R.drawable.ic_widget_prev,
                contentDescription = "上一首",
                size = 32.dp,
                iconSize = 16.dp,
                onClick = actionRunCallback<SkipPreviousAction>()
            )
            Spacer(modifier = GlanceModifier.width(6.dp))
            WidgetPlayPauseButton(
                isPlaying = snapshot.isPlaying,
                width = 44.dp,
                height = 36.dp,
                iconSize = 20.dp
            )
            Spacer(modifier = GlanceModifier.width(6.dp))
            WidgetIconButton(
                iconRes = R.drawable.ic_widget_next,
                contentDescription = "下一首",
                size = 32.dp,
                iconSize = 16.dp,
                onClick = actionRunCallback<SkipNextAction>()
            )
        }
    }
}

@Composable
private fun UpNextTrackRow(
    item: WidgetTrackPreview,
    positionNumber: Int
) {
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .cornerRadius(11.dp)
            .background(ColorProvider(WidgetRowSurface))
            .clickable(
                actionRunCallback<JumpToQueueIndexAction>(
                    actionParametersOf(WidgetActions.QUEUE_INDEX_KEY to item.queueIndex)
                )
            )
            .padding(horizontal = 10.dp, vertical = 7.dp),
        verticalAlignment = Alignment.Vertical.CenterVertically
    ) {
        Box(
            modifier = GlanceModifier
                .size(22.dp)
                .cornerRadius(7.dp)
                .background(ColorProvider(WidgetCardSurface)),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = positionNumber.toString(),
                style = TextStyle(
                    color = ColorProvider(WidgetTextMuted),
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium
                ),
                maxLines = 1
            )
        }

        Spacer(modifier = GlanceModifier.width(9.dp))

        Column(modifier = GlanceModifier.defaultWeight()) {
            Text(
                text = item.title,
                style = TextStyle(
                    color = ColorProvider(WidgetTextPrimary),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium
                ),
                maxLines = 1
            )
        }

        Spacer(modifier = GlanceModifier.width(8.dp))

        Text(
            text = item.artist,
            style = TextStyle(
                color = ColorProvider(WidgetTextMuted),
                fontSize = 11.sp
            ),
            maxLines = 1
        )
    }
}

@Composable
private fun WidgetCoverArt(
    coverBitmap: Bitmap?,
    size: Dp,
    cornerRadius: Dp
) {
    if (coverBitmap != null) {
        Image(
            provider = ImageProvider(coverBitmap),
            contentDescription = "专辑封面",
            contentScale = ContentScale.Crop,
            modifier = GlanceModifier
                .size(size)
                .cornerRadius(cornerRadius)
        )
    } else {
        Box(
            modifier = GlanceModifier
                .size(size)
                .cornerRadius(cornerRadius)
                .background(ColorProvider(WidgetPlaceholderSurface)),
            contentAlignment = Alignment.Center
        ) {
            Image(
                provider = ImageProvider(R.drawable.ic_widget_music_note),
                contentDescription = "glMusic",
                colorFilter = ColorFilter.tint(ColorProvider(WidgetTextSecondary)),
                modifier = GlanceModifier.size(size * 0.45f)
            )
        }
    }
}

@Composable
private fun WidgetPlayPauseButton(
    isPlaying: Boolean,
    width: Dp,
    height: Dp,
    iconSize: Dp
) {
    Box(
        modifier = GlanceModifier
            .width(width)
            .height(height)
            .cornerRadius(height / 2)
            .background(ColorProvider(WidgetAccent))
            .clickable(actionRunCallback<TogglePlayPauseAction>()),
        contentAlignment = Alignment.Center
    ) {
        Image(
            provider = ImageProvider(
                if (isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play
            ),
            contentDescription = if (isPlaying) "暂停" else "播放",
            colorFilter = ColorFilter.tint(ColorProvider(WidgetTextPrimary)),
            modifier = GlanceModifier.size(iconSize)
        )
    }
}

@Composable
private fun WidgetIconButton(
    iconRes: Int,
    contentDescription: String,
    size: Dp,
    iconSize: Dp,
    onClick: androidx.glance.action.Action
) {
    Box(
        modifier = GlanceModifier
            .size(size)
            .cornerRadius(size / 2)
            .background(ColorProvider(WidgetControlSurface))
            .clickable(onClick),
        contentAlignment = Alignment.Center
    ) {
        Image(
            provider = ImageProvider(iconRes),
            contentDescription = contentDescription,
            colorFilter = ColorFilter.tint(ColorProvider(WidgetTextPrimary)),
            modifier = GlanceModifier.size(iconSize)
        )
    }
}
