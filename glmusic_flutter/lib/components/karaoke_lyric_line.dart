import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/music.dart';
import '../providers/lyrics_style_provider.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/language_provider.dart';

/// Soft-edged karaoke sweep lyric line matching glMusic KaraokeLyricLineView.
class KaraokeLyricLine extends StatelessWidget {
  final String text;
  final bool isActive;
  final double progress;
  final TextStyle style;
  final TextAlign textAlign;
  final Color inactiveColor;

  const KaraokeLyricLine({
    super.key,
    required this.text,
    required this.isActive,
    required this.progress,
    required this.style,
    required this.textAlign,
    required this.inactiveColor,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final softGradient =
        context.select<ThemeProvider, LinearGradient>((t) => t.currentTheme.lyricSoftGradient);

    if (!isActive || progress <= 0.0) {
      return Text(
        text,
        textAlign: textAlign,
        style: style.copyWith(color: inactiveColor),
      );
    }

    if (progress >= 1.0) {
      return ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => softGradient.createShader(bounds),
        child: Text(
          text,
          textAlign: textAlign,
          style: style.copyWith(color: Colors.white),
        ),
      );
    }

    final p = progress.clamp(0.0, 1.0);
    final featherEnd = (p + 0.045).clamp(0.0, 1.0);

    return Stack(
      alignment: textAlign == TextAlign.center
          ? Alignment.center
          : Alignment.centerLeft,
      children: [
        Text(
          text,
          textAlign: textAlign,
          style: style.copyWith(color: inactiveColor),
        ),
        ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [0.0, p, featherEnd],
            ).createShader(bounds);
          },
          child: ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => softGradient.createShader(bounds),
            child: Text(
              text,
              textAlign: textAlign,
              style: style.copyWith(
                color: Colors.white,
                shadows: [
                  Shadow(
                    color: Colors.white.withValues(alpha: 0.26),
                    blurRadius: 16,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Isolated active-line subscriber so ONLY the active line repaints during karaoke playback.
class ActiveKaraokeLyricLine extends StatelessWidget {
  final LyricLine line;
  final TextStyle style;
  final TextAlign textAlign;
  final Color inactiveColor;

  const ActiveKaraokeLyricLine({
    super.key,
    required this.line,
    required this.style,
    required this.textAlign,
    required this.inactiveColor,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final player = context.read<PlayerProvider>();
    final offsetMs =
        context.select<LyricsStyleProvider, double>((s) => s.lyricOffsetMs);

    return ValueListenableBuilder<Duration>(
      valueListenable: player.positionNotifier,
      builder: (context, pos, _) {
        final effectiveSec =
            (pos.inMilliseconds / 1000.0 - offsetMs / 1000.0).clamp(0.0, double.infinity);
        final raw = line.progressAt(effectiveSec);
        // Quantize slightly to avoid micro-jitter repaints when paused/steady
        final progress =
            (raw > 0 && raw < 1) ? (raw * 200).round() / 200.0 : raw;
        return KaraokeLyricLine(
          text: line.text,
          isActive: true,
          progress: progress,
          style: style,
          textAlign: textAlign,
          inactiveColor: inactiveColor,
        );
      },
    );
  }
}
