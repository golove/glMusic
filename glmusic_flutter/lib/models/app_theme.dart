import 'package:flutter/material.dart';

/// Shared Obsidian Studio design tokens for consistent surface hierarchy
class AppColors {
  static const Color canvas = Color(0xFF0A0A0E);
  static const Color sidebarBg = Color(0xFF0E0F14);
  static const Color surface = Color(0xFF14151C);
  static const Color surfaceElevated = Color(0xFF1B1D26);
  static const Color surfaceHover = Color(0x12FFFFFF);
  static const Color borderSubtle = Color(0x10FFFFFF);
  static const Color borderLight = Color(0x1AFFFFFF);
  static const Color textPrimary = Color(0xFFF5F5F7);
  static const Color textSecondary = Color(0xA6FFFFFF);
  static const Color textMuted = Color(0x66FFFFFF);
  static const Color textSubtle = Color(0x42FFFFFF);
}

enum AppTheme {
  sakura('sakura', '绯红流光', 'Crimson Rose', 'Apple Music 典雅绯红 · 深邃质感'),
  mint('mint', '极光青岚', 'Aurora Mint', '清透翡翠青光 · 呼吸感十足'),
  ocean('ocean', '深海蔚蓝', 'Cobalt Tide', '沉静宝石蓝调 · 广阔无垠'),
  matcha('matcha', '森屿松烟', 'Forest Sage', '温润自然绿意 · 柔和护眼'),
  peach('peach', '琥珀暮光', 'Amber Sunset', '暖调落日鎏金 · 复古黑胶'),
  lavender('lavender', '秘境紫韵', 'Velvet Violet', '雅致罗兰星幕 · 夜间沉浸');

  final String key;
  final String label;
  final String englishName;
  final String description;

  const AppTheme(this.key, this.label, this.englishName, this.description);

  Color get primaryColor {
    switch (this) {
      case AppTheme.sakura:
        return const Color(0xFFFA2D48); // Apple Music signature crimson-rose
      case AppTheme.mint:
        return const Color(0xFF14B8A6);
      case AppTheme.ocean:
        return const Color(0xFF38BDF8);
      case AppTheme.matcha:
        return const Color(0xFF22C55E);
      case AppTheme.peach:
        return const Color(0xFFF59E0B);
      case AppTheme.lavender:
        return const Color(0xFFA78BFA);
    }
  }

  Color get secondaryColor {
    switch (this) {
      case AppTheme.sakura:
        return const Color(0xFFFF6B81);
      case AppTheme.mint:
        return const Color(0xFF2DD4BF);
      case AppTheme.ocean:
        return const Color(0xFF6366F1);
      case AppTheme.matcha:
        return const Color(0xFF84CC16);
      case AppTheme.peach:
        return const Color(0xFFFB7185);
      case AppTheme.lavender:
        return const Color(0xFFC084FC);
    }
  }

  Color get highlightColor {
    switch (this) {
      case AppTheme.sakura:
        return const Color(0xFFFFD6DE);
      case AppTheme.mint:
        return const Color(0xFFCCFBF1);
      case AppTheme.ocean:
        return const Color(0xFFE0F2FE);
      case AppTheme.matcha:
        return const Color(0xFFDCFCE7);
      case AppTheme.peach:
        return const Color(0xFFFEF3C7);
      case AppTheme.lavender:
        return const Color(0xFFF3E8FF);
    }
  }

  /// Subtle deep ambient aura tint for the studio background
  Color get ambientDeep {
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

  static AppTheme fromKey(String? key) {
    return AppTheme.values.firstWhere(
      (theme) => theme.key == key,
      orElse: () => AppTheme.sakura,
    );
  }
}
