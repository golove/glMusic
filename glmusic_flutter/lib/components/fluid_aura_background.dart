import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/artwork_palette_service.dart';

/// Hardware-friendly Apple Music Fluid Aura Mesh Background ported from glMusic FluidAuraNSView.
/// Automatically pauses its animation ticker when [isActive], [isPlaying], or [isFluidMotionEnabled] is false.
class FluidAuraBackground extends StatefulWidget {
  final int songId;
  final String artworkUrl;
  final bool isPlaying;
  final bool isActive;
  final bool isFluidMotionEnabled;

  const FluidAuraBackground({
    super.key,
    required this.songId,
    required this.artworkUrl,
    required this.isPlaying,
    required this.isActive,
    required this.isFluidMotionEnabled,
  });

  @override
  State<FluidAuraBackground> createState() => _FluidAuraBackgroundState();
}

class _FluidAuraBackgroundState extends State<FluidAuraBackground>
    with TickerProviderStateMixin {
  late final AnimationController _motionController;
  late final AnimationController _paletteController;

  ArtworkColorPalette _fromPalette = ArtworkColorPalette.defaultPalette;
  ArtworkColorPalette _targetPalette = ArtworkColorPalette.defaultPalette;
  int _lastRequestedSongId = -1;

  @override
  void initState() {
    super.initState();
    _motionController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    );
    _paletteController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
      value: 1.0,
    );
    _loadPalette();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant FluidAuraBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.songId != oldWidget.songId ||
        widget.artworkUrl != oldWidget.artworkUrl) {
      _loadPalette();
    }
    if (widget.isActive != oldWidget.isActive ||
        widget.isPlaying != oldWidget.isPlaying ||
        widget.isFluidMotionEnabled != oldWidget.isFluidMotionEnabled) {
      _syncMotion();
    }
  }

  void _syncMotion() {
    final shouldAnimate =
        widget.isActive && widget.isPlaying && widget.isFluidMotionEnabled;
    if (shouldAnimate) {
      if (!_motionController.isAnimating) {
        _motionController.repeat();
      }
    } else {
      if (_motionController.isAnimating) {
        _motionController.stop();
      }
    }
  }

  Future<void> _loadPalette() async {
    final reqId = widget.songId;
    _lastRequestedSongId = reqId;
    final palette = await ArtworkPaletteService()
        .extractFromUrl(widget.songId, widget.artworkUrl);
    if (!mounted || _lastRequestedSongId != reqId) return;
    if (palette == _targetPalette) return;

    setState(() {
      _fromPalette = ArtworkColorPalette.lerp(
        _fromPalette,
        _targetPalette,
        _paletteController.value,
      );
      _targetPalette = palette;
    });
    _paletteController.forward(from: 0.0);
  }

  @override
  void dispose() {
    _motionController.dispose();
    _paletteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: Listenable.merge([_motionController, _paletteController]),
            builder: (context, _) {
              final palette = ArtworkColorPalette.lerp(
                _fromPalette,
                _targetPalette,
                Curves.easeInOut.transform(_paletteController.value),
              );
              return CustomPaint(
                size: Size.infinite,
                painter: _FluidAuraPainter(
                  palette: palette,
                  phase: _motionController.value * 2 * math.pi,
                ),
              );
            },
          ),
          // Gentle uniform scrim keeping white lyrics crisp across bright covers
          IgnorePointer(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.16),
            ),
          ),
        ],
      ),
    );
  }
}

class _FluidOrbSpec {
  final double cx;
  final double cy;
  final double ax;
  final double ay;
  final double fx;
  final double fy;
  final double speedMul;

  const _FluidOrbSpec(
    this.cx,
    this.cy,
    this.ax,
    this.ay,
    this.fx,
    this.fy,
    this.speedMul,
  );
}

class _FluidAuraPainter extends CustomPainter {
  final ArtworkColorPalette palette;
  final double phase;

  const _FluidAuraPainter({
    required this.palette,
    required this.phase,
  });

  static const List<_FluidOrbSpec> _specs = [
    _FluidOrbSpec(0.22, 0.24, 0.16, 0.14, 1.0, 2.0, 1.0),
    _FluidOrbSpec(0.78, 0.26, 0.16, 0.14, 1.0, 1.0, 0.87),
    _FluidOrbSpec(0.24, 0.76, 0.16, 0.14, 2.0, 1.0, 1.15),
    _FluidOrbSpec(0.76, 0.74, 0.15, 0.14, 1.0, 2.0, 0.75),
    _FluidOrbSpec(0.50, 0.48, 0.20, 0.14, 1.0, 2.0, 1.25),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    final base0 = Color.lerp(palette.primary, palette.baseBackground, 0.44)!;
    final base1 = Color.lerp(palette.secondary, palette.baseBackground, 0.48)!;
    final base2 = Color.lerp(palette.ambient, palette.baseBackground, 0.44)!;

    final baseGrad = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [base0, base1, base2],
      stops: const [0.0, 0.5, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = baseGrad.createShader(rect));

    final maxDim = math.max(size.width, size.height);
    final orbRadius = maxDim * 0.68;
    final shimmerRadius = maxDim * 0.45;
    final colors = palette.colors;

    for (int i = 0; i < 4; i++) {
      final s = _specs[i];
      final theta = phase * s.speedMul;
      final center = Offset(
        (s.cx + s.ax * math.sin(theta * s.fx)) * size.width,
        (s.cy + s.ay * math.cos(theta * s.fy)) * size.height,
      );
      final clr = colors[i];
      final shader = RadialGradient(
        colors: [
          clr.withValues(alpha: 0.72),
          clr.withValues(alpha: 0.54),
          clr.withValues(alpha: 0.30),
          clr.withValues(alpha: 0.10),
          Colors.transparent,
        ],
        stops: const [0.0, 0.30, 0.60, 0.85, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: orbRadius));
      canvas.drawCircle(center, orbRadius, Paint()..shader = shader);
    }

    // 5th shimmer accent orb
    final s5 = _specs[4];
    final t5 = phase * s5.speedMul;
    final c5 = Offset(
      (s5.cx + s5.ax * math.sin(t5 * s5.fx)) * size.width,
      (s5.cy + s5.ay * math.cos(t5 * s5.fy)) * size.height,
    );
    final shimmerMid = Color.lerp(palette.accent, Colors.white, 0.55)!;
    final shimmerShader = RadialGradient(
      colors: [
        Colors.white.withValues(alpha: 0.22),
        shimmerMid.withValues(alpha: 0.16),
        shimmerMid.withValues(alpha: 0.06),
        Colors.transparent,
      ],
      stops: const [0.0, 0.32, 0.68, 1.0],
    ).createShader(Rect.fromCircle(center: c5, radius: shimmerRadius));
    canvas.drawCircle(c5, shimmerRadius, Paint()..shader = shimmerShader);
  }

  @override
  bool shouldRepaint(covariant _FluidAuraPainter oldDelegate) {
    return oldDelegate.phase != phase || oldDelegate.palette != palette;
  }
}
