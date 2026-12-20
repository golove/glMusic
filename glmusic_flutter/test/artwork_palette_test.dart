import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glmusic/services/artwork_palette_service.dart';

Uint8List _solidRgba(int r, int g, int b, {int a = 255, int count = 16}) {
  final list = Uint8List(count * 4);
  for (int i = 0; i < count; i++) {
    final o = i * 4;
    list[o] = r;
    list[o + 1] = g;
    list[o + 2] = b;
    list[o + 3] = a;
  }
  return list;
}

void main() {
  group('ArtworkPaletteService.extractFromRgba', () {
    test('extracts distinct primary and secondary hues from two-tone buffer', () {
      // 8 crimson pixels + 8 cyan-blue pixels
      final buf = Uint8List.fromList([
        ..._solidRgba(235, 35, 70, count: 8),
        ..._solidRgba(20, 170, 240, count: 8),
      ]);

      final palette = ArtworkPaletteService.extractFromRgba(buf, 4, 4);
      expect(palette, isNot(equals(ArtworkColorPalette.defaultPalette)));
      expect(palette.primary.toARGB32(), isNot(equals(palette.secondary.toARGB32())));
    });

    test('applies rich contrast complement for warm earth-tone covers', () {
      final buf = _solidRgba(205, 115, 35, count: 16);
      final palette = ArtworkPaletteService.extractFromRgba(buf, 4, 4);
      expect(palette, isNot(equals(ArtworkColorPalette.defaultPalette)));
      // Warm earth-tone fallback pairs warm primary with cool blue/violet complement
      final secHsv = HSVColor.fromColor(palette.secondary);
      expect(secHsv.hue, greaterThan(180));
    });

    test('falls back to defaultPalette for monochrome dark buffers', () {
      final buf = _solidRgba(12, 12, 14, count: 16);
      final palette = ArtworkPaletteService.extractFromRgba(buf, 4, 4);
      expect(palette, equals(ArtworkColorPalette.defaultPalette));
    });
  });
}
