import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class ArtworkColorPalette {
  final Color primary;
  final Color secondary;
  final Color accent;
  final Color ambient;
  final Color baseBackground;

  const ArtworkColorPalette({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.ambient,
    required this.baseBackground,
  });

  List<Color> get colors => [primary, secondary, accent, ambient];

  static const ArtworkColorPalette defaultPalette = ArtworkColorPalette(
    primary: Color(0xFF6175BF),
    secondary: Color(0xFF8A5CB3),
    accent: Color(0xFF4794AD),
    ambient: Color(0xFF70619E),
    baseBackground: Color(0xFF0A0D14),
  );

  static ArtworkColorPalette lerp(
    ArtworkColorPalette a,
    ArtworkColorPalette b,
    double t,
  ) {
    return ArtworkColorPalette(
      primary: Color.lerp(a.primary, b.primary, t) ?? b.primary,
      secondary: Color.lerp(a.secondary, b.secondary, t) ?? b.secondary,
      accent: Color.lerp(a.accent, b.accent, t) ?? b.accent,
      ambient: Color.lerp(a.ambient, b.ambient, t) ?? b.ambient,
      baseBackground:
          Color.lerp(a.baseBackground, b.baseBackground, t) ?? b.baseBackground,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ArtworkColorPalette &&
        other.primary == primary &&
        other.secondary == secondary &&
        other.accent == accent &&
        other.ambient == ambient &&
        other.baseBackground == baseBackground;
  }

  @override
  int get hashCode =>
      Object.hash(primary, secondary, accent, ambient, baseBackground);
}

class _ScalarSample {
  final double hue;
  final double saturation;
  final double brightness;
  final double score;

  const _ScalarSample({
    required this.hue,
    required this.saturation,
    required this.brightness,
    required this.score,
  });
}

/// Extracts vibrant multi-tone ambient palettes from album artwork,
/// ported from glMusic ArtworkColorPalette.swift.
class ArtworkPaletteService {
  static final ArtworkPaletteService _instance = ArtworkPaletteService._();
  factory ArtworkPaletteService() => _instance;
  ArtworkPaletteService._();

  static const int _maxCacheEntries = 100;
  final LinkedHashMap<int, ArtworkColorPalette> _cache =
      LinkedHashMap<int, ArtworkColorPalette>();
  final http.Client _http = http.Client();

  ArtworkColorPalette? getCached(int songId) {
    final hit = _cache.remove(songId);
    if (hit != null) {
      _cache[songId] = hit;
    }
    return hit;
  }

  Future<ArtworkColorPalette> extractFromUrl(int songId, String url) async {
    final cached = getCached(songId);
    if (cached != null) return cached;
    if (url.isEmpty) return ArtworkColorPalette.defaultPalette;

    try {
      final res =
          await _http.get(Uri.parse(url)).timeout(const Duration(seconds: 6));
      if (res.statusCode < 200 || res.statusCode >= 300 || res.bodyBytes.isEmpty) {
        return ArtworkColorPalette.defaultPalette;
      }
      final codec = await ui.instantiateImageCodec(
        res.bodyBytes,
        targetWidth: 24,
        targetHeight: 24,
      );
      final frame = await codec.getNextFrame();
      final byteData =
          await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final imgW = frame.image.width;
      final imgH = frame.image.height;
      frame.image.dispose();
      codec.dispose();

      if (byteData == null) return ArtworkColorPalette.defaultPalette;
      final palette = extractFromRgba(
        byteData.buffer.asUint8List(),
        imgW,
        imgH,
      );
      _cache[songId] = palette;
      while (_cache.length > _maxCacheEntries) {
        _cache.remove(_cache.keys.first);
      }
      return palette;
    } catch (_) {
      return ArtworkColorPalette.defaultPalette;
    }
  }

  /// Pure 3-pass scalar RGB->HSB palette extraction suitable for unit testing.
  static ArtworkColorPalette extractFromRgba(
    Uint8List rgba,
    int width,
    int height,
  ) {
    final totalBytes = math.min(rgba.length, width * height * 4);
    if (totalBytes < 4) return ArtworkColorPalette.defaultPalette;

    double maxSat = 0.0;
    _ScalarSample bestFirst = const _ScalarSample(
      hue: 0,
      saturation: 0,
      brightness: 0,
      score: -1,
    );
    final candidates = <_ScalarSample>[];

    for (int offset = 0; offset + 3 < totalBytes; offset += 4) {
      final alphaByte = rgba[offset + 3];
      if (alphaByte < 128) continue;

      final r = rgba[offset] / 255.0;
      final g = rgba[offset + 1] / 255.0;
      final b = rgba[offset + 2] / 255.0;

      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      final delta = maxC - minC;
      final bri = maxC;
      final sat = maxC > 0 ? (delta / maxC) : 0.0;

      if (sat > maxSat) maxSat = sat;

      if (bri < 0.12 || (sat < 0.10 && (bri < 0.20 || bri > 0.94))) {
        continue;
      }

      double hue = 0.0;
      if (delta > 0) {
        if (maxC == r) {
          hue = ((g - b) / delta) % 6.0;
          if (hue < 0) hue += 6.0;
        } else if (maxC == g) {
          hue = ((b - r) / delta) + 2.0;
        } else {
          hue = ((r - g) / delta) + 4.0;
        }
        hue /= 6.0;
      }

      final score = sat * 0.70 + bri * 0.30;
      final sample = _ScalarSample(
        hue: hue,
        saturation: sat,
        brightness: bri,
        score: score,
      );
      if (score > bestFirst.score) {
        bestFirst = sample;
      }
      if (sat >= 0.22) {
        candidates.add(sample);
      }
    }

    if (maxSat < 0.15 || bestFirst.score < 0) {
      return ArtworkColorPalette.defaultPalette;
    }

    _ScalarSample? secondary;
    double bestSecScore = -1.0;
    for (final sample in candidates) {
      if (sample.score <= bestSecScore) continue;
      final diff = (sample.hue - bestFirst.hue).abs();
      if (math.min(diff, 1.0 - diff) >= 0.15) {
        bestSecScore = sample.score;
        secondary = sample;
      }
    }

    _ScalarSample? accent;
    if (secondary != null) {
      double bestAccScore = -1.0;
      for (final sample in candidates) {
        if (sample.score <= bestAccScore) continue;
        final d1 = (sample.hue - bestFirst.hue).abs();
        final d2 = (sample.hue - secondary.hue).abs();
        if (math.min(d1, 1.0 - d1) >= 0.12 && math.min(d2, 1.0 - d2) >= 0.12) {
          bestAccScore = sample.score;
          accent = sample;
        }
      }
    }

    return _buildPalette(bestFirst, secondary, accent);
  }

  static ArtworkColorPalette _buildPalette(
    _ScalarSample first,
    _ScalarSample? secondary,
    _ScalarSample? accent,
  ) {
    final isWarmEarthTone = first.hue >= 0.03 && first.hue <= 0.15;

    if (isWarmEarthTone && secondary == null) {
      return ArtworkColorPalette(
        primary: _hsbColor(0.02, 0.88, 0.82),
        secondary: _hsbColor(0.66, 0.78, 0.72),
        accent: _hsbColor(0.82, 0.82, 0.76),
        ambient: _hsbColor(0.52, 0.74, 0.60),
        baseBackground: const Color(0xFF0A0D14),
      );
    }

    final primaryVibrant = _makeVibrantColor(first);
    final secondaryVibrant = secondary != null
        ? _makeVibrantColor(secondary)
        : _hsbColor((first.hue + 0.55) % 1.0, 0.78, 0.70);
    final accentVibrant = accent != null
        ? _makeVibrantColor(accent)
        : _hsbColor((first.hue + 0.78) % 1.0, 0.82, 0.76);
    final ambientVibrant = _hsbColor((first.hue + 0.35) % 1.0, 0.72, 0.56);

    return ArtworkColorPalette(
      primary: primaryVibrant,
      secondary: secondaryVibrant,
      accent: accentVibrant,
      ambient: ambientVibrant,
      baseBackground: const Color(0xFF0A0D14),
    );
  }

  static Color _makeVibrantColor(_ScalarSample s) {
    final boostedSat = (s.saturation * 1.35).clamp(0.75, 0.98);
    final boostedBri = (s.brightness * 1.25).clamp(0.60, 0.85);
    return _hsbColor(s.hue, boostedSat, boostedBri);
  }

  static Color _hsbColor(double h, double s, double v) {
    return HSVColor.fromAHSV(
      1.0,
      (h * 360.0).clamp(0.0, 360.0),
      s.clamp(0.0, 1.0),
      v.clamp(0.0, 1.0),
    ).toColor();
  }
}
