import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../providers/theme_provider.dart';
import '../providers/language_provider.dart';

class _BokehSpot {
  final double xRatio;
  final double yRatio;
  final double diameter;
  final double baseOpacity;
  final bool usesSecondary;

  const _BokehSpot({
    required this.xRatio,
    required this.yRatio,
    required this.diameter,
    required this.baseOpacity,
    required this.usesSecondary,
  });
}

/// Static luminous 8-spot city-night bokeh backdrop inspired by glMusic macOS.
/// Only animates smoothly for 350ms when the active theme changes (0% idle CPU/GPU cost).
class NightBokehBackground extends StatelessWidget {
  const NightBokehBackground({super.key});

  static const List<_BokehSpot> _spots = [
    _BokehSpot(xRatio: 0.82, yRatio: 0.15, diameter: 310, baseOpacity: 0.13, usesSecondary: false),
    _BokehSpot(xRatio: 0.15, yRatio: 0.20, diameter: 250, baseOpacity: 0.11, usesSecondary: true),
    _BokehSpot(xRatio: 0.50, yRatio: 0.70, diameter: 280, baseOpacity: 0.095, usesSecondary: false),
    _BokehSpot(xRatio: 0.88, yRatio: 0.82, diameter: 260, baseOpacity: 0.115, usesSecondary: true),
    _BokehSpot(xRatio: 0.70, yRatio: 0.28, diameter: 145, baseOpacity: 0.15, usesSecondary: true),
    _BokehSpot(xRatio: 0.08, yRatio: 0.48, diameter: 120, baseOpacity: 0.14, usesSecondary: false),
    _BokehSpot(xRatio: 0.32, yRatio: 0.62, diameter: 130, baseOpacity: 0.13, usesSecondary: true),
    _BokehSpot(xRatio: 0.78, yRatio: 0.75, diameter: 145, baseOpacity: 0.14, usesSecondary: false),
  ];

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final theme = context.watch<ThemeProvider>();

    return IgnorePointer(
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: theme.primaryColor),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        builder: (context, primary, _) {
          return TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: theme.secondaryColor),
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeInOut,
            builder: (context, secondary, _) {
              return CustomPaint(
                size: Size.infinite,
                painter: _NightBokehPainter(
                  primary: primary ?? theme.primaryColor,
                  secondary: secondary ?? theme.secondaryColor,
                  isLight: theme.isLight,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _NightBokehPainter extends CustomPainter {
  final Color primary;
  final Color secondary;
  final bool isLight;

  const _NightBokehPainter({
    required this.primary,
    required this.secondary,
    required this.isLight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 1. Deep Obsidian Studio base
    canvas.drawRect(rect, Paint()..color = AppColors.canvas);

    // 2. Subtle atmospheric veil (kept faint so the dark grey dominates)
    canvas.drawRect(rect, Paint()..color = primary.withValues(alpha: 0.025));

    // 3. Top-to-center soft ambient gradient wash
    final wash = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.center,
      colors: [
        primary.withValues(alpha: 0.055),
        secondary.withValues(alpha: 0.028),
        Colors.transparent,
      ],
    );
    canvas.drawRect(rect, Paint()..shader = wash.createShader(rect));

    // 4. 8 luminous city-night bokeh orbs
    for (final spot in NightBokehBackground._spots) {
      final color = spot.usesSecondary ? secondary : primary;
      final center = Offset(size.width * spot.xRatio, size.height * spot.yRatio);
      final radius = spot.diameter / 2;
      final shader = RadialGradient(
        colors: [
          color.withValues(alpha: spot.baseOpacity * 0.62),
          color.withValues(alpha: spot.baseOpacity * 0.40),
          color.withValues(alpha: spot.baseOpacity * 0.12),
          Colors.transparent,
        ],
        stops: const [0.0, 0.35, 0.70, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));

      canvas.drawCircle(center, radius, Paint()..shader = shader);
    }
  }

  @override
  bool shouldRepaint(covariant _NightBokehPainter oldDelegate) {
    return oldDelegate.primary != primary ||
        oldDelegate.secondary != secondary ||
        oldDelegate.isLight != isLight;
  }
}
