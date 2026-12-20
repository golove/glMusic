import 'dart:async';
import 'package:flutter/foundation.dart';
import 'player_provider.dart';
import '../l10n/app_strings.dart';

enum SleepTimerKind { none, minutes, endOfSong }

/// Sleep timer manager with smooth final 10-second volume fade-out.
class SleepTimerProvider extends ChangeNotifier {
  static const List<int> minutePresets = [15, 30, 45, 60];

  SleepTimerKind _kind = SleepTimerKind.none;
  int _presetMinutes = 0;
  int _remainingSeconds = 0;
  Timer? _timer;
  PlayerProvider? _attachedPlayer;
  double? _savedVolumeBeforeFade;

  bool get isActive => _kind != SleepTimerKind.none;
  SleepTimerKind get kind => _kind;
  int get presetMinutes => _presetMinutes;
  int get remainingSeconds => _remainingSeconds;

  String get shortBadgeText {
    switch (_kind) {
      case SleepTimerKind.none:
        return '';
      case SleepTimerKind.endOfSong:
        return S.thisSongBadge;
      case SleepTimerKind.minutes:
        if (_remainingSeconds >= 60) {
          return '${(_remainingSeconds / 60).ceil()}m';
        }
        return '${_remainingSeconds}s';
    }
  }

  String get remainingFormatted {
    switch (_kind) {
      case SleepTimerKind.none:
        return '';
      case SleepTimerKind.endOfSong:
        return S.stopAfterCurrentSongLong;
      case SleepTimerKind.minutes:
        final m = _remainingSeconds ~/ 60;
        final s = _remainingSeconds % 60;
        return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
  }

  void startMinutes(int minutes, PlayerProvider player) {
    _cancelInternal(restoreVolume: true);
    _attachedPlayer = player;
    _kind = SleepTimerKind.minutes;
    _presetMinutes = minutes;
    _remainingSeconds = minutes * 60;
    notifyListeners();

    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void startEndOfSong(PlayerProvider player) {
    _cancelInternal(restoreVolume: true);
    _attachedPlayer = player;
    _kind = SleepTimerKind.endOfSong;
    _presetMinutes = 0;
    _remainingSeconds = 0;
    notifyListeners();
  }

  /// Called by [PlayerProvider] when a track reaches natural completion.
  /// Returns `true` if sleep timer handled completion and paused playback.
  bool handleSongCompleted() {
    if (_kind != SleepTimerKind.endOfSong) return false;
    final player = _attachedPlayer;
    _cancelInternal(restoreVolume: false);
    if (player != null && player.isPlaying) {
      player.togglePlayPause();
    }
    notifyListeners();
    return true;
  }

  void cancel() {
    if (!isActive) return;
    _cancelInternal(restoreVolume: true);
    notifyListeners();
  }

  void _onTick() {
    if (_kind != SleepTimerKind.minutes) return;
    _remainingSeconds--;

    final player = _attachedPlayer;
    if (_remainingSeconds <= 10 && _remainingSeconds > 0 && player != null) {
      _savedVolumeBeforeFade ??= player.volume;
      final factor = _remainingSeconds / 10.0;
      player.applyTemporaryFadeGain(_savedVolumeBeforeFade! * factor);
    }

    if (_remainingSeconds <= 0) {
      final restoreVol = _savedVolumeBeforeFade;
      _cancelInternal(restoreVolume: false);
      if (player != null) {
        if (player.isPlaying) {
          player.togglePlayPause().then((_) {
            if (restoreVol != null) {
              player.setVolume(restoreVol);
            }
          });
        } else if (restoreVol != null) {
          player.setVolume(restoreVol);
        }
      }
    }

    notifyListeners();
  }

  void _cancelInternal({required bool restoreVolume}) {
    _timer?.cancel();
    _timer = null;
    if (restoreVolume && _savedVolumeBeforeFade != null && _attachedPlayer != null) {
      _attachedPlayer!.applyTemporaryFadeGain(_savedVolumeBeforeFade!);
    }
    _savedVolumeBeforeFade = null;
    _kind = SleepTimerKind.none;
    _presetMinutes = 0;
    _remainingSeconds = 0;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
