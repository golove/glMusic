import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../providers/theme_provider.dart';

/// Ultra-soft Obsidian Studio ambient mesh light canvas.
/// Replaces noisy crisp bokeh dots with calm, editorial multi-layered radial washes.
class NightBokehBackground extends StatefulWidget {
  const NightBokehBackground({super.key});

  @override
  State<NightBokehBackground> createState() => _NightBokehBackgroundState();
}

class _NightBokehBackgroundState extends State<NightBokehBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            size: Size.infinite,
            painter: _AmbientMeshPainter(
              theme: theme.currentTheme,
              phase: _controller.value * 2 * math.pi,
            ),
          );
        },
      ),
    );
  }
}

class _AmbientMeshPainter extends CustomPainter {
  final AppTheme theme;
  final double phase;

  _AmbientMeshPainter({
    required this.theme,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 1. Deep obsidian studio base
    canvas.drawRect(rect, Paint()..color = AppColors.canvas);

    // 2. Subtle top-left-to-bottom-right tonal depth wash
    final baseWash = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        theme.ambientDeep.withValues(alpha: 0.42),
        AppColors.canvas,
        const Color(0xFF0C0D13),
      ],
      stops: const [0.0, 0.48, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = baseWash.createShader(rect));

    // 3. Three massive ultra-soft organic aurora washes (no hard circles or rims)
    final dx1 = math.sin(phase) * 32;
    final dy1 = math.cos(phase * 0.8) * 24;
    _drawSoftMeshOrb(
      canvas,
      center: Offset(size.width * 0.78 + dx1, size.height * 0.14 + dy1),
      radius: math.max(size.width * 0.44, 420),
      color: theme.primaryColor,
      opacity: 0.11,
    );

    final dx2 = math.cos(phase * 0.7) * 28;
    final dy2 = math.sin(phase) * 26;
    _drawSoftMeshOrb(
      canvas,
      center: Offset(size.width * 0.28 + dx2, size.height * 0.08 + dy2),
      radius: math.max(size.width * 0.36, 360),
      color: theme.secondaryColor,
      opacity: 0.075,
    );

    final dx3 = math.sin(phase * 0.6 + 1.4) * 24;
    final dy3 = math.cos(phase * 0.9 + 0.8) * 20;
    _drawSoftMeshOrb(
      canvas,
      center: Offset(size.width * 0.62 + dx3, size.height * 0.88 + dy3),
      radius: math.max(size.width * 0.40, 380),
      color: theme.ambientDeep,
      opacity: 0.32,
    );
  }

  void _drawSoftMeshOrb(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
    required double opacity,
  }) {
    final shader = RadialGradient(
      colors: [
        color.withValues(alpha: opacity),
        color.withValues(alpha: opacity * 0.42),
        color.withValues(alpha: opacity * 0.10),
        Colors.transparent,
      ],
      stops: const [0.0, 0.38, 0.72, 1.0],
    ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawCircle(center, radius, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _AmbientMeshPainter oldDelegate) {
    return oldDelegate.phase != phase || oldDelegate.theme != theme;
  }
}
