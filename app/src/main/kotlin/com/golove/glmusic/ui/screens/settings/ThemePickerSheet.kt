package com.golove.glmusic.ui.screens.settings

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
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.DarkMode
import androidx.compose.material.icons.rounded.LightMode
import androidx.compose.material.icons.rounded.Palette
import androidx.compose.material.icons.rounded.Smartphone
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.golove.glmusic.ui.theme.AppearanceMode
import com.golove.glmusic.ui.theme.GlMusicTheme
import com.golove.glmusic.ui.theme.GlThemeId
import com.golove.glmusic.ui.theme.LocalGlThemePalette

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ThemePickerSheet(
    currentThemeId: String,
    currentAppearanceMode: String,
    onSelectTheme: (GlThemeId) -> Unit,
    onSelectAppearance: (AppearanceMode) -> Unit,
    onDismiss: () -> Unit
) {
    val palette = LocalGlThemePalette.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = palette.modalBackground,
        contentColor = palette.textPrimary
    ) {
        ThemePickerContent(
            currentThemeId = currentThemeId,
            currentAppearanceMode = currentAppearanceMode,
            onSelectTheme = onSelectTheme,
            onSelectAppearance = onSelectAppearance
        )
    }
}

@Composable
fun ThemePickerContent(
    currentThemeId: String,
    currentAppearanceMode: String,
    onSelectTheme: (GlThemeId) -> Unit,
    onSelectAppearance: (AppearanceMode) -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = LocalGlThemePalette.current
    val activeTheme = GlThemeId.fromId(currentThemeId)
    val activeMode = AppearanceMode.fromRaw(currentAppearanceMode)

    Column(
        modifier = modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(horizontal = 20.dp)
            .padding(bottom = 24.dp)
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(34.dp)
                    .clip(CircleShape)
                    .background(Brush.linearGradient(palette.previewGradient)),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Rounded.Palette,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(18.dp)
                )
            }
            Column {
                Text(
                    text = "主题与外观",
                    color = palette.textPrimary,
                    fontSize = 19.sp,
                    fontWeight = FontWeight.Bold
                )
                Text(
                    text = "6 套精选氛围配色 · 实时切换",
                    color = palette.textSecondary,
                    fontSize = 12.5.sp
                )
            }
        }

        Spacer(modifier = Modifier.height(18.dp))

        Text(
            text = "明暗模式",
            color = palette.textSecondary,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold
        )
        Spacer(modifier = Modifier.height(8.dp))

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(palette.chipBackground)
                .padding(4.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            AppearanceMode.entries.forEach { mode ->
                val selected = mode == activeMode
                val icon = when (mode) {
                    AppearanceMode.SYSTEM -> Icons.Rounded.Smartphone
                    AppearanceMode.LIGHT -> Icons.Rounded.LightMode
                    AppearanceMode.DARK -> Icons.Rounded.DarkMode
                }
                Row(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(10.dp))
                        .background(
                            if (selected) palette.surfaceFrostedStrong else Color.Transparent
                        )
                        .clickable { onSelectAppearance(mode) }
                        .padding(vertical = 9.dp),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(
                        imageVector = icon,
                        contentDescription = null,
                        tint = if (selected) palette.accent else palette.textSecondary,
                        modifier = Modifier.size(16.dp)
                    )
                    Spacer(modifier = Modifier.width(5.dp))
                    Text(
                        text = mode.label,
                        color = if (selected) palette.textPrimary else palette.textSecondary,
                        fontSize = 13.sp,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(18.dp))

        Text(
            text = "氛围色板",
            color = palette.textSecondary,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold
        )
        Spacer(modifier = Modifier.height(10.dp))

        LazyVerticalGrid(
            columns = GridCells.Fixed(2),
            verticalArrangement = Arrangement.spacedBy(10.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            modifier = Modifier.fillMaxWidth()
        ) {
            items(GlThemeId.entries, key = { it.id }) { theme ->
                val isSelected = theme == activeTheme
                val borderColor = if (isSelected) palette.accent else palette.divider
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(palette.surfaceFrosted)
                        .border(
                            width = if (isSelected) 1.5.dp else 0.8.dp,
                            color = borderColor,
                            shape = RoundedCornerShape(16.dp)
                        )
                        .clickable { onSelectTheme(theme) }
                        .padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(34.dp)
                            .clip(CircleShape)
                            .background(
                                Brush.linearGradient(
                                    listOf(theme.previewStart, theme.previewEnd)
                                )
                            ),
                        contentAlignment = Alignment.Center
                    ) {
                        if (isSelected) {
                            Icon(
                                imageVector = Icons.Rounded.Check,
                                contentDescription = "已选择",
                                tint = Color.White,
                                modifier = Modifier.size(18.dp)
                            )
                        }
                    }
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = theme.title,
                            color = palette.textPrimary,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                        Text(
                            text = theme.subtitle,
                            color = palette.textSecondary,
                            fontSize = 11.5.sp
                        )
                    }
                }
            }
        }
    }
}

@Preview(showBackground = true)
@Composable
fun ThemePickerPreview() {
    GlMusicTheme(themeId = GlThemeId.LAVENDER.id, appearanceMode = "light") {
        Box(modifier = Modifier.background(LocalGlThemePalette.current.modalBackground)) {
            ThemePickerContent(
                currentThemeId = GlThemeId.LAVENDER.id,
                currentAppearanceMode = AppearanceMode.SYSTEM.rawValue,
                onSelectTheme = {},
                onSelectAppearance = {},
                modifier = Modifier.padding(top = 16.dp)
            )
        }
    }
}
