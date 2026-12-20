import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';

enum LyricsAlignment {
  leading('leading'),
  center('center');

  final String key;
  const LyricsAlignment(this.key);

  String get label =>
      this == LyricsAlignment.center ? S.alignCenter : S.alignLeft;

  TextAlign get textAlign =>
      this == LyricsAlignment.center ? TextAlign.center : TextAlign.left;

  CrossAxisAlignment get crossAxisAlignment => this == LyricsAlignment.center
      ? CrossAxisAlignment.center
      : CrossAxisAlignment.start;

  Alignment get alignment =>
      this == LyricsAlignment.center ? Alignment.center : Alignment.centerLeft;

  static LyricsAlignment fromKey(String? key) => LyricsAlignment.values
      .firstWhere((e) => e.key == key, orElse: () => LyricsAlignment.leading);
}

enum LyricsFontSize {
  standard('standard', 24, 19, 16, 13.5, 10),
  large('large', 30, 23, 20, 16, 14),
  huge('huge', 36, 27, 24, 19, 18);

  final String key;
  final double activeSize;
  final double inactiveSize;
  final double activeTransSize;
  final double inactiveTransSize;
  final double lineSpacing;

  String get label {
    switch (this) {
      case LyricsFontSize.standard:
        return S.fontSizeStandard;
      case LyricsFontSize.large:
        return S.fontSizeLarge;
      case LyricsFontSize.huge:
        return S.fontSizeHuge;
    }
  }

  const LyricsFontSize(
    this.key,
    this.activeSize,
    this.inactiveSize,
    this.activeTransSize,
    this.inactiveTransSize,
    this.lineSpacing,
  );

  static LyricsFontSize fromKey(String? key) => LyricsFontSize.values
      .firstWhere((e) => e.key == key, orElse: () => LyricsFontSize.standard);
}

enum LyricsAnimationMode {
  karaoke('karaoke'),
  spotlight('spotlight');

  final String key;
  const LyricsAnimationMode(this.key);

  String get label =>
      this == LyricsAnimationMode.spotlight ? S.spotlightEffect : S.karaokeEffect;

  static LyricsAnimationMode fromKey(String? key) =>
      LyricsAnimationMode.values.firstWhere(
        (e) => e.key == key,
        orElse: () => LyricsAnimationMode.karaoke,
      );
}

/// Persisted lyric typography, alignment, karaoke/spotlight animation, and offset manager.
class LyricsStyleProvider extends ChangeNotifier {
  static const _kAlignment = 'glmusic_lyrics_alignment';
  static const _kFontSize = 'glmusic_lyrics_font_size';
  static const _kAnimMode = 'glmusic_lyrics_anim_mode';
  static const _kDepthBlur = 'glmusic_lyrics_depth_blur';
  static const _kShowTrans = 'glmusic_show_translation';
  static const _kFluidMotion = 'glmusic_lyrics_fluid_motion';
  static const _kOffsetMs = 'glmusic_lyrics_offset_ms';

  LyricsAlignment _alignment = LyricsAlignment.leading;
  LyricsFontSize _fontSize = LyricsFontSize.standard;
  LyricsAnimationMode _animationMode = LyricsAnimationMode.karaoke;
  bool _isDepthBlurEnabled = true;
  bool _showTranslation = true;
  bool _isFluidMotionEnabled = true;
  double _lyricOffsetMs = 0.0;

  LyricsAlignment get alignment => _alignment;
  LyricsFontSize get fontSize => _fontSize;
  LyricsAnimationMode get animationMode => _animationMode;
  bool get isDepthBlurEnabled => _isDepthBlurEnabled;
  bool get showTranslation => _showTranslation;
  bool get isFluidMotionEnabled => _isFluidMotionEnabled;
  double get lyricOffsetMs => _lyricOffsetMs;

  LyricsStyleProvider() {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _alignment = LyricsAlignment.fromKey(prefs.getString(_kAlignment));
      _fontSize = LyricsFontSize.fromKey(prefs.getString(_kFontSize));
      _animationMode = LyricsAnimationMode.fromKey(prefs.getString(_kAnimMode));
      _isDepthBlurEnabled = prefs.getBool(_kDepthBlur) ?? true;
      _showTranslation = prefs.getBool(_kShowTrans) ?? true;
      _isFluidMotionEnabled = prefs.getBool(_kFluidMotion) ?? true;
      _lyricOffsetMs =
          (prefs.getDouble(_kOffsetMs) ?? 0.0).clamp(-2000.0, 2000.0);
      notifyListeners();
    } catch (_) {}
  }

  void setAlignment(LyricsAlignment value) {
    if (_alignment == value) return;
    _alignment = value;
    notifyListeners();
    _saveString(_kAlignment, value.key);
  }

  void setFontSize(LyricsFontSize value) {
    if (_fontSize == value) return;
    _fontSize = value;
    notifyListeners();
    _saveString(_kFontSize, value.key);
  }

  void setAnimationMode(LyricsAnimationMode value) {
    if (_animationMode == value) return;
    _animationMode = value;
    notifyListeners();
    _saveString(_kAnimMode, value.key);
  }

  void setDepthBlurEnabled(bool value) {
    if (_isDepthBlurEnabled == value) return;
    _isDepthBlurEnabled = value;
    notifyListeners();
    _saveBool(_kDepthBlur, value);
  }

  void setShowTranslation(bool value) {
    if (_showTranslation == value) return;
    _showTranslation = value;
    notifyListeners();
    _saveBool(_kShowTrans, value);
  }

  void toggleTranslation() => setShowTranslation(!_showTranslation);

  void setFluidMotionEnabled(bool value) {
    if (_isFluidMotionEnabled == value) return;
    _isFluidMotionEnabled = value;
    notifyListeners();
    _saveBool(_kFluidMotion, value);
  }

  void adjustOffsetMs(double delta) {
    setOffsetMs(_lyricOffsetMs + delta);
  }

  void setOffsetMs(double value) {
    final clamped = value.clamp(-2000.0, 2000.0);
    if (_lyricOffsetMs == clamped) return;
    _lyricOffsetMs = clamped;
    notifyListeners();
    SharedPreferences.getInstance()
        .then((p) => p.setDouble(_kOffsetMs, clamped))
        .catchError((_) => false);
  }

  void _saveString(String key, String value) {
    SharedPreferences.getInstance()
        .then((p) => p.setString(key, value))
        .catchError((_) => false);
  }

  void _saveBool(String key, bool value) {
    SharedPreferences.getInstance()
        .then((p) => p.setBool(key, value))
        .catchError((_) => false);
  }
}
