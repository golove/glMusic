import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

/// Shared Obsidian Studio design tokens for consistent surface hierarchy
class AppColors {
  /// Light/dark mode switch, set by ThemeProvider. All tokens below
  /// resolve against it, so flipping it re-skins the whole app.
  static bool isLight = false;

  static Color get canvas =>
      isLight ? const Color(0xFFE7E4E0) : const Color(0xFF161616);
  static Color get sidebarBg =>
      isLight ? const Color(0xFFECE9E5) : const Color(0xFF101010);
  static Color get surface =>
      isLight ? const Color(0xFFF1EEE9) : const Color(0xFF1E1E1E);
  static Color get surfaceElevated =>
      isLight ? const Color(0xFFF6F3EF) : const Color(0xFF262626);
  static Color get surfaceHover =>
      isLight ? const Color(0x0D000000) : const Color(0x14FFFFFF);
  static Color get borderSubtle =>
      isLight ? const Color(0x14000000) : const Color(0x12FFFFFF);
  static Color get borderLight =>
      isLight ? const Color(0x1F000000) : const Color(0x1FFFFFFF);
  static Color get textPrimary =>
      isLight ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
  static Color get textSecondary =>
      isLight ? const Color(0xCC1A1A1A) : const Color(0xD1FFFFFF);
  static Color get textMuted =>
      isLight ? const Color(0x991A1A1A) : const Color(0xA1FFFFFF);
  static Color get textSubtle =>
      isLight ? const Color(0x731A1A1A) : const Color(0x7AFFFFFF);
}

enum AppTheme {
  sakura('sakura', '樱花柔粉', 'Sakura Pink'),
  mint('mint', '薄荷清风', 'Mint Breeze'),
  ocean('ocean', '海风清蓝', 'Sea Breeze'),
  matcha('matcha', '抹茶初夏', 'Matcha Green'),
  peach('peach', '蜜桃日落', 'Peach Sunset'),
  lavender('lavender', '薰衣草紫', 'Lavender Mist');

  final String key;
  final String chineseName;
  final String englishName;

  const AppTheme(this.key, this.chineseName, this.englishName);

  /// Theme name in the current UI language.
  String get label => S.isEn ? englishName : chineseName;

  /// The other language's name, shown as the small secondary line in
  /// the theme picker so it never duplicates [label].
  String get secondaryName => S.isEn ? chineseName : englishName;

  String get description {
    switch (this) {
      case AppTheme.sakura:
        return S.isEn
            ? 'Soft and light · classic Apple Music crimson'
            : '温润轻盈 · Apple Music 经典绯红质感';
      case AppTheme.mint:
        return S.isEn
            ? 'Fresh and cool · a breath of early spring'
            : '灵动清凉 · 初春微风般听觉呼吸感';
      case AppTheme.ocean:
        return S.isEn
            ? 'Clear azure · classic sea-blue mood'
            : '澄澈蔚蓝 · 还原经典水蓝意境';
      case AppTheme.matcha:
        return S.isEn
            ? 'Natural and calm · forest-toned comfort'
            : '自然素雅 · 森林系治愈色调';
      case AppTheme.peach:
        return S.isEn
            ? 'Warm orange energy · sunset on the turntable'
            : '元气暖橙 · 落日余晖洒在唱片机上';
      case AppTheme.lavender:
        return S.isEn
            ? 'Dreamy violet · elegant late-night immersion'
            : '梦幻罗兰 · 雅致轻奢夜间沉浸';
    }
  }

  Color get primaryColor {
    switch (this) {
      case AppTheme.sakura:
        return const Color(0xFFF5405E);
      case AppTheme.mint:
        return const Color(0xFF0FBA82);
      case AppTheme.ocean:
        return const Color(0xFF0DA6E8);
      case AppTheme.matcha:
        return const Color(0xFF17A34A);
      case AppTheme.peach:
        return const Color(0xFFFA7317);
      case AppTheme.lavender:
        return const Color(0xFF8C5CF5);
    }
  }

  Color get secondaryColor {
    switch (this) {
      case AppTheme.sakura:
        return const Color(0xFFFC738C);
      case AppTheme.mint:
        return const Color(0xFF05B5D4);
      case AppTheme.ocean:
        return const Color(0xFF3B82F5);
      case AppTheme.matcha:
        return const Color(0xFF85CC17);
      case AppTheme.peach:
        return const Color(0xFFFC9440);
      case AppTheme.lavender:
        return const Color(0xFFAD61FA);
    }
  }

  Color get highlightColor {
    switch (this) {
      case AppTheme.sakura:
        return const Color(0xFFFFE0EB);
      case AppTheme.mint:
        return const Color(0xFFB3FFEB);
      case AppTheme.ocean:
        return const Color(0xFFC2F0FF);
      case AppTheme.matcha:
        return const Color(0xFFEBFFB8);
      case AppTheme.peach:
        return const Color(0xFFFFEBC7);
      case AppTheme.lavender:
        return const Color(0xFFEDDBFF);
    }
  }

  Color get lyricSoftPrimary {
    switch (this) {
      case AppTheme.sakura:
        return const Color(0xFFFAB3BF);
      case AppTheme.mint:
        return const Color(0xFF9EE3CC);
      case AppTheme.ocean:
        return const Color(0xFF9EDBF5);
      case AppTheme.matcha:
        return const Color(0xFFA3DBB8);
      case AppTheme.peach:
        return const Color(0xFFFCC7A3);
      case AppTheme.lavender:
        return const Color(0xFFD1BDFA);
    }
  }

  Color get lyricSoftSecondary {
    switch (this) {
      case AppTheme.sakura:
        return const Color(0xFFFCC7D1);
      case AppTheme.mint:
        return const Color(0xFF9CE0ED);
      case AppTheme.ocean:
        return const Color(0xFFB0CCFA);
      case AppTheme.matcha:
        return const Color(0xFFCFEBA3);
      case AppTheme.peach:
        return const Color(0xFFFCD4B3);
      case AppTheme.lavender:
        return const Color(0xFFDEBFFD);
    }
  }

  LinearGradient get lyricSoftGradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Colors.white,
      Colors.white.withValues(alpha: 0.96),
      lyricSoftPrimary,
      lyricSoftSecondary,
    ],
    stops: const [0.0, 0.35, 0.75, 1.0],
  );

  /// Subtle deep ambient aura tint for the studio background
  Color get ambientDeep {
    if (AppColors.isLight) {
      return Color.lerp(Colors.white, primaryColor, 0.16)!;
    }
    switch (this) {
      case AppTheme.sakura:
        return const Color(0xFF3D0C18);
      case AppTheme.mint:
        return const Color(0xFF0A2E2C);
      case AppTheme.ocean:
        return const Color(0xFF0B2242);
      case AppTheme.matcha:
        return const Color(0xFF0D2B19);
      case AppTheme.peach:
        return const Color(0xFF3A1D08);
      case AppTheme.lavender:
        return const Color(0xFF231340);
    }
  }

  List<Color> get gradientColors => [primaryColor, secondaryColor];

  Color get tintColor => primaryColor.withValues(alpha: 0.12);

  /// Sidebar glass tint: dark grey base with a whisper of the selected
  /// theme colour, slightly darker than the canvas. Kept light so the
  /// frosted pass-through stays visible (user: previous 0.30/0.74 too浓).
  Color get sidebarTint => AppColors.isLight
      ? Color.lerp(Colors.white, primaryColor, 0.05)!
          .withValues(alpha: 0.94)
      : Color.lerp(const Color(0xFF101010), primaryColor, 0.10)!
          .withValues(alpha: 0.92);

  /// Floating capsule (player bar) glass tint, same recipe, a touch lighter.
  Color get capsuleTint => AppColors.isLight
      ? Color.lerp(Colors.white, primaryColor, 0.05)!
          .withValues(alpha: 0.68)
      : Color.lerp(const Color(0xFF1A1A1A), primaryColor, 0.10)!
          .withValues(alpha: 0.58);

  /// Dark gradient card colours: theme-tinted dark grey, diagonal falloff.
  List<Color> get cardGradientColors => AppColors.isLight
      ? [
          Color.lerp(Colors.white, primaryColor, 0.14)!
              .withValues(alpha: 0.95),
          Color.lerp(const Color(0xFFF2F2F5), secondaryColor, 0.08)!
              .withValues(alpha: 0.98),
        ]
      : [
          Color.lerp(const Color(0xFF2A2A2A), primaryColor, 0.30)!
              .withValues(alpha: 0.92),
          Color.lerp(const Color(0xFF141414), secondaryColor, 0.18)!
              .withValues(alpha: 0.96),
        ];

  static AppTheme fromKey(String? key) {
    return AppTheme.values.firstWhere(
      (theme) => theme.key == key,
      orElse: () => AppTheme.sakura,
    );
  }
}
