import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

class AudioService {
  static final AudioService _instance = AudioService._internal();
  factory AudioService() => _instance;
  AudioService._internal() {
    _init();
  }

  late final AudioPlayer _player;
  double _targetVolume = 0.8;
  int _fadeGen = 0;

  Stream<Duration> get onPositionChanged => _player.onPositionChanged;
  Stream<Duration> get onDurationChanged => _player.onDurationChanged;
  Stream<PlayerState> get onPlayerStateChanged => _player.onPlayerStateChanged;
  Stream<void> get onPlayerComplete => _player.onPlayerComplete;

  PlayerState get state => _player.state;

  void _init() {
    _player = AudioPlayer();
    // Default FramePositionUpdater fires every frame while playing,
    // driving constant CPU. Poll position 4x/s instead.
    _player.positionUpdater = TimerPositionUpdater(
      getPosition: _player.getCurrentPosition,
      interval: const Duration(milliseconds: 250),
    );
    _player.setReleaseMode(ReleaseMode.stop);
  }

  static String normalizeUrl(String rawUrl) {
    // Unblock sources (Kuwo etc.) often return plain http URLs;
    // AVPlayer on macOS rejects them via ATS (DarwinAudioError:
    // Failed to set source). Those CDNs serve https, so upgrade.
    final parsed = Uri.tryParse(rawUrl);
    if (parsed != null && parsed.scheme == 'http') {
      final host = parsed.host.toLowerCase();
      if (host.endsWith('.kuwo.cn') ||
          host == 'kuwo.cn' ||
          host.endsWith('.music.126.net') ||
          host == 'music.126.net') {
        return parsed.replace(scheme: 'https').toString();
      }
    }
    return rawUrl;
  }

  /// Silently probe a URL's actual audio duration with a throwaway
  /// player. This is the only reliable snippet test: unblock/core
  /// responses can carry a full-length `time` field while the file
  /// itself is a 5-second trial. Returns null when unknown (timeout
  /// or platform error) so callers can accept-and-monitor instead.
  Future<Duration?> probeDuration(String rawUrl) async {
    final probe = AudioPlayer();
    try {
      await probe
          .setSource(UrlSource(normalizeUrl(rawUrl)))
          .timeout(const Duration(seconds: 8));
      var dur = await probe.getDuration();
      if (dur == null || dur.inMilliseconds <= 0) {
        dur = await probe.onDurationChanged
            .firstWhere((d) => d.inMilliseconds > 0)
            .timeout(const Duration(seconds: 3));
      }
      return dur;
    } catch (e) {
      debugPrint('[AudioService] probeDuration failed: $e');
      return null;
    } finally {
      try {
        await probe.dispose();
      } catch (_) {}
    }
  }

  /// Micro-fade out (35ms) -> stop -> playUrl -> micro-fade in (55ms)
  /// to eliminate hard PCM clicks/pops during track switches.
  Future<void> playUrl(String rawUrl, {Duration? initialPosition}) async {
    final url = normalizeUrl(rawUrl);
    final gen = ++_fadeGen;
    try {
      if (_player.state == PlayerState.playing && _targetVolume > 0.02) {
        await _rampVolume(_targetVolume, 0.0, const Duration(milliseconds: 35), gen);
      }
      if (gen != _fadeGen) return;

      await _player.stop();
      await _player.setVolume(0.0);
      // Bad/unreachable source URLs (e.g. unblock fallbacks) can make
      // the platform player hang inside play() instead of throwing.
      // Bound it so callers can surface an error / auto-skip.
      await _player
          .play(
            UrlSource(url),
            position: initialPosition,
          )
          .timeout(const Duration(seconds: 10));
      if (gen != _fadeGen) return;

      await _rampVolume(0.0, _targetVolume, const Duration(milliseconds: 55), gen);
    } catch (e) {
      debugPrint('[AudioService] playUrl error: $e');
      // Reset to a clean stopped state; never let cleanup hang either.
      try {
        await _player.stop().timeout(const Duration(seconds: 2));
      } catch (_) {}
      try {
        await _player.setVolume(_targetVolume);
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> playFile(String path, {Duration? initialPosition}) async {
    final gen = ++_fadeGen;
    if (_player.state == PlayerState.playing && _targetVolume > 0.02) {
      await _rampVolume(_targetVolume, 0.0, const Duration(milliseconds: 35), gen);
    }
    if (gen != _fadeGen) return;
    await _player.stop();
    await _player.setVolume(0.0);
    await _player
        .play(DeviceFileSource(path), position: initialPosition)
        .timeout(const Duration(seconds: 10));
    if (gen != _fadeGen) return;
    await _rampVolume(0.0, _targetVolume, const Duration(milliseconds: 55), gen);
  }

  Future<void> pause() async {
    final gen = ++_fadeGen;
    if (_player.state == PlayerState.playing && _targetVolume > 0.02) {
      await _rampVolume(_targetVolume, 0.0, const Duration(milliseconds: 25), gen);
    }
    if (gen != _fadeGen) return;
    await _player.pause();
    await _player.setVolume(_targetVolume);
  }

  Future<void> resume() async {
    final gen = ++_fadeGen;
    await _player.setVolume(0.0);
    await _player.resume().timeout(const Duration(seconds: 5));
    await _rampVolume(0.0, _targetVolume, const Duration(milliseconds: 40), gen);
  }

  Future<void> stop() async {
    _fadeGen++;
    await _player.stop();
    await _player.setVolume(_targetVolume);
  }

  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  Future<void> setVolume(double volume) async {
    _fadeGen++;
    _targetVolume = volume.clamp(0.0, 1.0);
    await _player.setVolume(_targetVolume);
  }

  /// Temporary gain scaling (used by sleep timer fade-out without overwriting [_targetVolume]).
  Future<void> setEffectiveGain(double volume) async {
    _fadeGen++;
    await _player.setVolume(volume.clamp(0.0, 1.0));
  }

  Future<void> _rampVolume(
    double from,
    double to,
    Duration duration,
    int gen,
  ) async {
    const int steps = 4;
    final stepMs = (duration.inMilliseconds / steps).round().clamp(4, 50);
    for (int i = 1; i <= steps; i++) {
      if (gen != _fadeGen) return;
      final t = i / steps;
      final vol = from + (to - from) * t;
      await _player.setVolume(vol.clamp(0.0, 1.0));
      if (i < steps) {
        await Future.delayed(Duration(milliseconds: stepMs));
      }
    }
  }

  void dispose() {
    _fadeGen++;
    _player.dispose();
  }
}
