package com.golove.glmusic.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

enum class AppearanceMode(
    val rawValue: String,
    val label: String
) {
    SYSTEM("system", "跟随系统"),
    LIGHT("light", "浅色"),
    DARK("dark", "深色");

    companion object {
        fun fromRaw(raw: String?): AppearanceMode =
            entries.firstOrNull { it.rawValue.equals(raw, ignoreCase = true) } ?: SYSTEM
    }
}

enum class GlThemeId(
    val id: String,
    val title: String,
    val subtitle: String,
    val previewStart: Color,
    val previewEnd: Color,
    val accentLight: Color,
    val accentDark: Color,
    val secondaryGlow: Color,
    val bgLightStops: List<Color>,
    val bgDarkStops: List<Color>
) {
    CORAL(
        id = "coral",
        title = "珊瑚绯红",
        subtitle = "经典活力",
        previewStart = Color(0xFFFA2E47),
        previewEnd = Color(0xFFFF7A8F),
        accentLight = Color(0xFFFA2D48),
        accentDark = Color(0xFFFF4663),
        secondaryGlow = Color(0xFF5856D6),
        bgLightStops = listOf(Color(0xFFFEE7E9), Color(0xFFFBEDF4), Color(0xFFEFE7FB)),
        bgDarkStops = listOf(Color(0xFF2D161D), Color(0xFF1F121D), Color(0xFF14101C))
    ),
    OCEAN_MINT(
        id = "oceanMint",
        title = "海风薄荷",
        subtitle = "清新海浪",
        previewStart = Color(0xFF0DB399),
        previewEnd = Color(0xFF38C7E0),
        accentLight = Color(0xFF0CAF95),
        accentDark = Color(0xFF2ED5BE),
        secondaryGlow = Color(0xFF32ADE6),
        bgLightStops = listOf(Color(0xFFE2F9F1), Color(0xFFEBF7F9), Color(0xFFE4EFFC)),
        bgDarkStops = listOf(Color(0xFF0F2A27), Color(0xFF0E1F24), Color(0xFF0E1620))
    ),
    SKY_BLUE(
        id = "skyBlue",
        title = "晴空蔚蓝",
        subtitle = "澄澈晴空",
        previewStart = Color(0xFF297DF5),
        previewEnd = Color(0xFF6BBDFF),
        accentLight = Color(0xFF287DF5),
        accentDark = Color(0xFF5CA6FF),
        secondaryGlow = Color(0xFF30B0C7),
        bgLightStops = listOf(Color(0xFFE2EFFE), Color(0xFFE9F1FC), Color(0xFFE7ECFE)),
        bgDarkStops = listOf(Color(0xFF132137), Color(0xFF101B2D), Color(0xFF0F1424))
    ),
    SAGE_GREEN(
        id = "sageGreen",
        title = "鼠尾草绿",
        subtitle = "森系松弛",
        previewStart = Color(0xFF2EA36B),
        previewEnd = Color(0xFF85D194),
        accentLight = Color(0xFF2EA26B),
        accentDark = Color(0xFF52D18F),
        secondaryGlow = Color(0xFF00C7BE),
        bgLightStops = listOf(Color(0xFFE6F9E9), Color(0xFFEDF7EF), Color(0xFFE9F2E7)),
        bgDarkStops = listOf(Color(0xFF132A1C), Color(0xFF102018), Color(0xFF0F1814))
    ),
    LAVENDER(
        id = "lavender",
        title = "薰衣草紫",
        subtitle = "温柔暮紫",
        previewStart = Color(0xFF7859F5),
        previewEnd = Color(0xFFBD9EFF),
        accentLight = Color(0xFF7859F4),
        accentDark = Color(0xFFA88FFF),
        secondaryGlow = Color(0xFFFF2D55),
        bgLightStops = listOf(Color(0xFFEFE7FE), Color(0xFFF2ECFC), Color(0xFFF6E8F6)),
        bgDarkStops = listOf(Color(0xFF241937), Color(0xFF1C162D), Color(0xFF141222))
    ),
    SUNSET_PEACH(
        id = "sunsetPeach",
        title = "落日柑橘",
        subtitle = "落日余温",
        previewStart = Color(0xFFF27029),
        previewEnd = Color(0xFFFFAB66),
        accentLight = Color(0xFFF17029),
        accentDark = Color(0xFFFF944A),
        secondaryGlow = Color(0xFFFF2D55),
        bgLightStops = listOf(Color(0xFFFEEBDE), Color(0xFFFCEFE7), Color(0xFFF9E9F0)),
        bgDarkStops = listOf(Color(0xFF321C14), Color(0xFF251716), Color(0xFF1A1218))
    );

    fun toPalette(isDark: Boolean): GlThemePalette {
        val accent = if (isDark) accentDark else accentLight
        val bgStops = if (isDark) bgDarkStops else bgLightStops
        return GlThemePalette(
            themeId = this,
            isDark = isDark,
            accent = accent,
            accentSoft = accent.copy(alpha = if (isDark) 0.22f else 0.14f),
            secondaryGlow = secondaryGlow,
            previewGradient = listOf(previewStart, previewEnd),
            backgroundStops = bgStops,
            surfaceFrosted = if (isDark) {
                Color(0xFF1B2029).copy(alpha = 0.72f)
            } else {
                Color.White.copy(alpha = 0.74f)
            },
            surfaceFrostedStrong = if (isDark) {
                Color(0xFF202631).copy(alpha = 0.90f)
            } else {
                Color.White.copy(alpha = 0.88f)
            },
            surfaceBorder = if (isDark) {
                Color.White.copy(alpha = 0.12f)
            } else {
                Color.White.copy(alpha = 0.82f)
            },
            textPrimary = if (isDark) Color(0xFFF4F6FA) else Color(0xFF14171F),
            textSecondary = if (isDark) Color(0xFFA5AEBE) else Color(0xFF5A6270),
            textTertiary = if (isDark) Color(0xFF6F7889) else Color(0xFF8E95A3),
            chipBackground = if (isDark) {
                Color.White.copy(alpha = 0.08f)
            } else {
                Color.Black.copy(alpha = 0.05f)
            },
            divider = if (isDark) {
                Color.White.copy(alpha = 0.08f)
            } else {
                Color.Black.copy(alpha = 0.06f)
            },
            modalBackground = if (isDark) Color(0xFF161A22) else Color(0xFFF6F8FB)
        )
    }

    companion object {
        fun fromId(id: String?): GlThemeId =
            entries.firstOrNull { it.id.equals(id, ignoreCase = true) } ?: OCEAN_MINT
    }
}

@Immutable
data class GlThemePalette(
    val themeId: GlThemeId,
    val isDark: Boolean,
    val accent: Color,
    val accentSoft: Color,
    val secondaryGlow: Color,
    val previewGradient: List<Color>,
    val backgroundStops: List<Color>,
    val surfaceFrosted: Color,
    val surfaceFrostedStrong: Color,
    val surfaceBorder: Color,
    val textPrimary: Color,
    val textSecondary: Color,
    val textTertiary: Color,
    val chipBackground: Color,
    val divider: Color,
    val modalBackground: Color
)

val LocalGlThemePalette = staticCompositionLocalOf {
    GlThemeId.OCEAN_MINT.toPalette(isDark = false)
}

private val GlTypography = Typography(
    headlineSmall = TextStyle(
        fontSize = 22.sp,
        fontWeight = FontWeight.Bold,
        letterSpacing = (-0.3).sp
    ),
    titleLarge = TextStyle(
        fontSize = 20.sp,
        fontWeight = FontWeight.Bold,
        letterSpacing = (-0.2).sp
    ),
    titleMedium = TextStyle(
        fontSize = 16.sp,
        fontWeight = FontWeight.SemiBold
    ),
    bodyLarge = TextStyle(
        fontSize = 15.sp,
        fontWeight = FontWeight.Normal
    ),
    bodyMedium = TextStyle(
        fontSize = 13.5.sp,
        fontWeight = FontWeight.Normal
    ),
    labelMedium = TextStyle(
        fontSize = 12.sp,
        fontWeight = FontWeight.Medium
    )
)

@Composable
fun GlMusicTheme(
    themeId: String = GlThemeId.OCEAN_MINT.id,
    appearanceMode: String = AppearanceMode.SYSTEM.rawValue,
    content: @Composable () -> Unit
) {
    val systemDark = isSystemInDarkTheme()
    val resolvedMode = AppearanceMode.fromRaw(appearanceMode)
    val isDark = when (resolvedMode) {
        AppearanceMode.SYSTEM -> systemDark
        AppearanceMode.LIGHT -> false
        AppearanceMode.DARK -> true
    }
    val resolvedTheme = GlThemeId.fromId(themeId)
    val palette = resolvedTheme.toPalette(isDark = isDark)

    val colorScheme = if (isDark) {
        darkColorScheme(
            primary = palette.accent,
            onPrimary = Color.White,
            secondary = palette.secondaryGlow,
            background = palette.backgroundStops.last(),
            surface = Color(0xFF1A1F28),
            surfaceVariant = Color(0xFF232935),
            onBackground = palette.textPrimary,
            onSurface = palette.textPrimary,
            onSurfaceVariant = palette.textSecondary
        )
    } else {
        lightColorScheme(
            primary = palette.accent,
            onPrimary = Color.White,
            secondary = palette.secondaryGlow,
            background = palette.backgroundStops.first(),
            surface = Color.White,
            surfaceVariant = Color(0xFFF1F4F8),
            onBackground = palette.textPrimary,
            onSurface = palette.textPrimary,
            onSurfaceVariant = palette.textSecondary
        )
    }

    CompositionLocalProvider(LocalGlThemePalette provides palette) {
        MaterialTheme(
            colorScheme = colorScheme,
            typography = GlTypography,
            content = content
        )
    }
}
