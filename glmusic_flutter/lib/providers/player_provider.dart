import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_strings.dart';
import '../models/music.dart';
import '../services/audio_service.dart';
import '../services/lyrics_parser.dart';
import '../services/rust_core_service.dart';
import 'download_provider.dart';

class NavDestination {
  final String route;
  final int? id;
  final String? title;
  final dynamic meta;

  const NavDestination(
    this.route, {
    this.id,
    this.title,
    this.meta,
  });

  @override
  bool operator ==(Object other) {
    return other is NavDestination &&
        other.route == route &&
        other.id == id &&
        other.title == title &&
        identical(other.meta, meta);
  }

  @override
  int get hashCode => Object.hash(route, id, title, meta);
}

class PlayerProvider extends ChangeNotifier {
  final AudioService _audio = AudioService();
  final RustCoreService _core = RustCoreService();

  // High-frequency tick notifiers decoupled from ChangeNotifier so the app shell
  // never rebuilds 10x/sec during playback.
  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> durationNotifier = ValueNotifier(Duration.zero);
  final ValueNotifier<int> currentLyricIndexNotifier = ValueNotifier(-1);

  Song? _currentSong;
  bool _isPlaying = false;
  bool _isLoading = false;
  double _volume = 0.8;
  double _lastVolume = 0.8;
  SoundQuality _soundQuality = SoundQuality.exhigh;
  AudioQualitySpec? _currentAudioSpec;
  PlayRepeatMode _repeatMode = PlayRepeatMode.all;
  bool _isShuffled = false;

  List<Song> _queue = [];
  List<Song> _originalQueue = [];
  int _currentIndex = -1;

  // Personal FM: queue is fed by /api/personal_fm batches; near the
  // tail we refill instead of wrapping to the head, so the stream
  // never repeats from the start. Playing a non-FM queue (or a song
  // outside the FM queue) exits FM mode.
  bool _isPersonalFm = false;
  bool _isFmLoading = false;
  bool _isFmRefilling = false;
  String Function()? _fmErrorBuilder;
  final Set<int> _fmTrashedIds = {};

  List<LyricLine> _lyrics = [];
  double _lyricOffsetMs = 0.0;

  bool _isShowingLyrics = false;
  bool _isShowingQueue = false;

  final Set<int> _likedSongIds = {};
  List<Song> _history = [];
  List<Song> _favorites = [];

  // Cloud user session & playlists
  UserProfile? _userProfile;
  List<Playlist> _userPlaylists = [];
  List<Playlist> _subscribedPlaylists = [];

  String Function()? _playbackErrorBuilder;
  Timer? _autoSkipTimer;
  int _playSessionId = 0;
  // Consecutive auto-skip failures; capped so a queue full of
  // unplayable tracks cannot loop forever wrapping around.
  int _consecutiveFailures = 0;
  static const int _maxAutoSkips = 5;
  // URL currently loaded in the player; every URL already tried this
  // session (snippet/dead candidates are never retried), a bounded
  // snippet-refetch counter, and a resolving guard so duration events
  // fired mid-resolution cannot start a competing resolution.
  String? _currentUrl;
  final Set<String> _triedUrls = {};
  int _snippetAttempts = 0;
  bool _isResolvingUrl = false;

  // Bounded preload caches for upcoming tracks
  static const int _maxPreloadEntries = 8;
  final Map<int, (String, AudioQualitySpec?)> _preloadedUrls = {};
  final Map<int, List<LyricLine>> _preloadedLyrics = {};
  int? _preloadingSongId;

  // Optional callback invoked when a track naturally completes (used by SleepTimerProvider).
  bool Function()? onTrackNaturalComplete;

  // Navigation stack
  final List<NavDestination> _navStack = [const NavDestination('home')];
  int _navIndex = 0;

  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _stateSub;
  StreamSubscription? _completeSub;

  // Getters
  Song? get currentSong => _currentSong;
  bool get isPlaying => _isPlaying;
  bool get isLoading => _isLoading;
  Duration get currentPosition => positionNotifier.value;
  Duration get totalDuration => durationNotifier.value;
  double get volume => _volume;
  bool get isMuted => _volume == 0;
  SoundQuality get soundQuality => _soundQuality;
  AudioQualitySpec? get currentAudioSpec => _currentAudioSpec;
  PlayRepeatMode get repeatMode => _repeatMode;
  bool get isShuffled => _isShuffled;
  List<Song> get queue => _queue;
  int get currentIndex => _currentIndex;
  bool get isPersonalFm => _isPersonalFm;
  bool get isFmLoading => _isFmLoading;
  String? get fmError => _fmErrorBuilder?.call();
  List<LyricLine> get lyrics => _lyrics;
  int get currentLyricIndex => currentLyricIndexNotifier.value;
  bool get isShowingLyrics => _isShowingLyrics;
  bool get isShowingQueue => _isShowingQueue;
  Set<int> get likedSongIds => _likedSongIds;
  List<Song> get history => _history;
  List<Song> get favorites => _favorites;
  UserProfile? get userProfile => _userProfile;
  List<Playlist> get userPlaylists => _userPlaylists;
  List<Playlist> get subscribedPlaylists => _subscribedPlaylists;
  String? get playbackErrorMessage => _playbackErrorBuilder?.call();

  Duration _lastTickCheck = Duration.zero;
  NavDestination get currentNav => _navStack[_navIndex];
  bool get canGoBack => _navIndex > 0;
  bool get canGoForward => _navIndex < _navStack.length - 1;

  PlayerProvider() {
    _initAudioListeners();
    _loadInitialData();
  }

  void _initAudioListeners() {
    _posSub = _audio.onPositionChanged.listen((pos) {
      // Throttle UI position updates to 10/s: full-rate ticks repaint the
      // player bar (and its backdrop blur) every frame while playing.
      if ((pos - positionNotifier.value).abs() >=
          const Duration(milliseconds: 100)) {
        positionNotifier.value = pos;
      }
      // Lyric/preload checks at 4/s, not every position tick.
      if ((pos - _lastTickCheck).abs() >=
          const Duration(milliseconds: 250)) {
        _lastTickCheck = pos;
        _updateLyricIndex(pos.inMilliseconds / 1000.0);
        _checkPreloadNextSong(pos);
      }
    });

    _durSub = _audio.onDurationChanged.listen((dur) {
      if (dur.inMilliseconds > 0) {
        durationNotifier.value = dur;
        _checkSnippetDuration(dur);
      }
    });

    _stateSub = _audio.onPlayerStateChanged.listen((state) {
      final playing = state == PlayerState.playing;
      if (_isPlaying != playing) {
        _isPlaying = playing;
        notifyListeners();
      }
    });

    _completeSub = _audio.onPlayerComplete.listen((_) {
      _handlePlaybackComplete();
    });
  }

  Future<void> _loadInitialData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _volume = prefs.getDouble('glmusic_volume') ?? 0.8;
      _lastVolume = _volume > 0 ? _volume : 0.8;
      _audio.setVolume(_volume);

      final qualityCode = prefs.getString('glmusic_sound_quality');
      if (qualityCode != null) {
        _soundQuality = SoundQuality.values.firstWhere(
          (q) => q.code == qualityCode,
          orElse: () => SoundQuality.exhigh,
        );
      }

      final repeatName = prefs.getString('glmusic_repeat_mode');
      if (repeatName != null) {
        _repeatMode = PlayRepeatMode.values.firstWhere(
          (r) => r.name == repeatName,
          orElse: () => PlayRepeatMode.all,
        );
      }

      _isShuffled = prefs.getBool('glmusic_is_shuffled') ?? false;
      _lyricOffsetMs = prefs.getDouble('glmusic_lyrics_offset_ms') ?? 0.0;

      final localResults = await Future.wait([
        _core.getHistory(),
        _core.getFavorites(),
      ]);
      _history = localResults[0];
      _favorites = localResults[1];
      for (final s in _favorites) {
        _likedSongIds.add(s.id);
      }
      notifyListeners();

      // Check existing cloud login session
      await refreshUserSession();
    } catch (_) {}
  }

  Future<void> refreshUserSession() async {
    final profile = await _core.getLoginStatus();
    if (profile == null) return;
    _userProfile = profile;
    notifyListeners();
    await _loadUserCloudData(profile.userId);
  }

  Future<void> onLoginSuccess(UserProfile profile) async {
    _userProfile = profile;
    _core.invalidateUserCaches();
    notifyListeners();
    await _loadUserCloudData(profile.userId);
  }

  Future<void> _loadUserCloudData(int uid) async {
    if (uid <= 0) return;
    try {
      final results = await Future.wait([
        _core.getUserPlaylists(uid, limit: 60),
        _core.getLikeList(uid),
      ]);
      final allPlaylists = results[0] as List<Playlist>;
      final likeIds = results[1] as List<int>;

      _userPlaylists = allPlaylists
          .where((p) => p.userId == uid && !p.name.contains('喜欢的音乐'))
          .toList();
      _subscribedPlaylists =
          allPlaylists.where((p) => p.userId != uid).toList();
      if (likeIds.isNotEmpty) {
        _likedSongIds.addAll(likeIds);
      }
      notifyListeners();

      // Pull the cloud "liked" playlist into favorites so every
      // red-heart song shows under 我喜欢的音乐.
      final likedPlaylist = allPlaylists.where(
        (p) => p.name.contains('喜欢的音乐'),
      );
      if (likedPlaylist.isNotEmpty) {
        final (_, cloudSongs) =
            await _core.getPlaylistDetail(likedPlaylist.first.id);
        if (cloudSongs.isNotEmpty) {
          final cloudIds = cloudSongs.map((s) => s.id).toSet();
          _favorites = [
            ...cloudSongs,
            ..._favorites.where((s) => !cloudIds.contains(s.id)),
          ];
          _likedSongIds.addAll(cloudIds);
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  Future<void> logout() async {
    await _core.logout();
    // FM needs login; stop refilling a stream that can no longer load.
    _isPersonalFm = false;
    _fmErrorBuilder = null;
    _userProfile = null;
    _userPlaylists = [];
    _subscribedPlaylists = [];
    _likedSongIds
      ..clear()
      ..addAll(_favorites.map((s) => s.id));
    notifyListeners();
  }

  void updateLyricOffsetMs(double offsetMs) {
    _lyricOffsetMs = offsetMs;
    _updateLyricIndex(positionNotifier.value.inMilliseconds / 1000.0);
  }

  void _checkPreloadNextSong(Duration currentPos) {
    final totalSec = durationNotifier.value.inSeconds;
    if (_queue.isEmpty || totalSec < 25) return;
    if (currentPos.inSeconds < totalSec - 14) return;

    // FM tail: refill the stream instead of preloading the head song
    // (the modulo wrap below would preload a repeat).
    if (_isPersonalFm && _currentIndex >= _queue.length - 1) {
      _maybeRefillFm();
      return;
    }
    final nextIndex = (_currentIndex + 1) % _queue.length;
    final nextSong = _queue[nextIndex];
    if (_preloadedUrls.containsKey(nextSong.id) ||
        _preloadingSongId == nextSong.id) {
      return;
    }

    _preloadingSongId = nextSong.id;
    Future.wait([
      _core.getSongUrlWithSpec(
        nextSong.id,
        quality: _soundQuality,
        name: nextSong.name,
        artist: nextSong.artistText,
        duration: nextSong.duration ~/ 1000,
      ),
      _core.getLyric(nextSong.id),
    ]).then((results) {
      final urlResult = results[0] as (String?, AudioQualitySpec?);
      final lyricLines = results[1] as List<LyricLine>;
      final url = urlResult.$1;
      if (url != null && url.isNotEmpty) {
        if (_preloadedUrls.length >= _maxPreloadEntries) {
          _preloadedUrls.remove(_preloadedUrls.keys.first);
        }
        _preloadedUrls[nextSong.id] = (url, urlResult.$2);
      }
      if (lyricLines.isNotEmpty) {
        if (_preloadedLyrics.length >= _maxPreloadEntries) {
          _preloadedLyrics.remove(_preloadedLyrics.keys.first);
        }
        _preloadedLyrics[nextSong.id] = lyricLines;
      }
      _preloadingSongId = null;
    }).catchError((_) {
      _preloadingSongId = null;
    });
  }

  void _updateLyricIndex(double currentTimeSec) {
    if (_lyrics.isEmpty) return;
    final adjusted =
        (currentTimeSec - (_lyricOffsetMs / 1000.0)).clamp(0.0, double.infinity);
    final idx = LyricsParser.findActiveIndex(_lyrics, adjusted);
    if (idx != currentLyricIndexNotifier.value) {
      currentLyricIndexNotifier.value = idx;
    }
  }

  void _handlePlaybackComplete() {
    if (onTrackNaturalComplete?.call() == true) {
      return;
    }
    // FM is an endless stream: repeat-one must not pin it to one song.
    if (_repeatMode == PlayRepeatMode.one && !_isPersonalFm) {
      seek(Duration.zero);
      _audio.resume();
      return;
    }
    next();
  }

  bool _isSnippetDuration(Duration actual, Song song) {
    return song.duration > 90000 &&
        actual.inMilliseconds > 0 &&
        actual.inMilliseconds < song.duration * 0.5;
  }

  /// Iterate URL candidates from diverse sources, silently probing
  /// each candidate's actual duration before playing it. A candidate
  /// whose file is a trial snippet (whatever its metadata claims) is
  /// rejected and the next source is tried. Only when every source
  /// fails do we play the longest snippet found, with a message.
  /// Returns true when something is playing.
  Future<bool> _resolveAndPlay(
    Song song,
    int sessionId, {
    SoundQuality? quality,
    Duration? startAt,
    (String, AudioQualitySpec?)? preloaded,
  }) async {
    _isResolvingUrl = true;
    // Downloaded songs play from disk first: offline, instant,
    // and never a trial snippet. Fall through to network
    // candidates only if the local file fails to play.
    try {
      final localPath = await DownloadProvider().localFilePath(song.id);
      if (localPath != null && sessionId == _playSessionId) {
        _currentUrl = null;
        await _audio.playFile(localPath, initialPosition: startAt);
        if (sessionId != _playSessionId) return false;
        _isPlaying = true;
        _playbackErrorBuilder = null;
        debugPrint('[Player] playing ${song.name} from download');
        notifyListeners();
        return true;
      }
    } catch (e) {
      debugPrint('[Player] local file play failed, resolving online: $e');
    } finally {
      _isResolvingUrl = false;
    }
    _isResolvingUrl = true;
    (String, AudioQualitySpec?, String)? fallback;
    var fallbackMs = -1;
    try {
      Stream<(String, AudioQualitySpec?, bool, String)> candidates() async* {
        if (preloaded != null) {
          yield (preloaded.$1, preloaded.$2, false, 'preload');
        }
        yield* _core.songUrlCandidates(
          song.id,
          quality: quality ?? _soundQuality,
          name: song.name,
          artist: song.artistText,
          duration: song.duration ~/ 1000,
          excludeUrls: _triedUrls,
        );
      }

      await for (final candidate in candidates()) {
        if (sessionId != _playSessionId) return false;
        final url = candidate.$1;
        if (!_triedUrls.add(url)) continue;
        final source = candidate.$4;
        if (candidate.$3) {
          debugPrint('[Player] candidate $source trial-flagged, skipping');
          fallback ??= (url, candidate.$2, source);
          continue;
        }
        Duration? probed;
        if (song.duration > 90000) {
          probed = await _audio.probeDuration(url);
          if (sessionId != _playSessionId) return false;
          debugPrint(
              '[Player] candidate $source probed=${probed?.inSeconds}s song=${song.duration ~/ 1000}s');
          if (probed == null) {
            // Dead/unplayable source (e.g. Kuwo FLAC AVPlayer rejects):
            // keep as last-resort fallback instead of playing it and
            // throwing, which also froze the debugger on exceptions.
            fallback ??= (url, candidate.$2, source);
            continue;
          }
          if (_isSnippetDuration(probed, song)) {
            if (probed.inMilliseconds > fallbackMs) {
              fallbackMs = probed.inMilliseconds;
              fallback = (url, candidate.$2, source);
            }
            continue;
          }
        }
        try {
          if (candidate.$2 != null) _currentAudioSpec = candidate.$2!;
          _currentUrl = url;
          await _audio.playUrl(url, initialPosition: startAt);
          if (sessionId != _playSessionId) return false;
          _isPlaying = true;
          _playbackErrorBuilder = null;
          debugPrint('[Player] playing ${song.name} via $source');
          notifyListeners();
          return true;
        } catch (e) {
          debugPrint('[Player] candidate $source play failed: $e');
          continue;
        }
      }

      if (fallback != null && sessionId == _playSessionId) {
        debugPrint('[Player] all sources snippet/dead, playing fallback ${fallback.$3}');
        if (fallback.$2 != null) _currentAudioSpec = fallback.$2!;
        _currentUrl = fallback.$1;
        await _audio.playUrl(fallback.$1, initialPosition: startAt);
        if (sessionId != _playSessionId) return false;
        _isPlaying = true;
        _playbackErrorBuilder = () => S.trialOnlyError(song.name);
        notifyListeners();
        return true;
      }
      return false;
    } finally {
      _isResolvingUrl = false;
    }
  }

  /// Safety net for candidates whose probe was inconclusive: if the
  /// loaded audio turns out far shorter than the song, resolve again
  /// excluding every URL already tried (bounded attempts).
  void _checkSnippetDuration(Duration actual) {
    final song = _currentSong;
    if (song == null || _isResolvingUrl) return;
    if (!_isSnippetDuration(actual, song)) return;
    if (_snippetAttempts >= 2) return;
    _snippetAttempts++;
    final sessionId = _playSessionId;
    debugPrint(
      '[Player] snippet detected: ${song.name} actual='
      '${actual.inSeconds}s song=${song.duration ~/ 1000}s '
      'host=${Uri.tryParse(_currentUrl ?? '')?.host}, refetching attempt $_snippetAttempts',
    );
    () async {
      final ok = await _resolveAndPlay(song, sessionId,
          quality: SoundQuality.standard);
      if (!ok && sessionId == _playSessionId) {
        _playbackErrorBuilder = () => S.trialOnlyError(song.name);
        notifyListeners();
      }
    }();
  }

  Future<void> playSong(
    Song song, {
    List<Song>? newQueue,
    int? index,
    Duration? startAt,
    bool isAutoSkip = false,
    bool fromPersonalFm = false,
  }) async {
    if (!isAutoSkip) _consecutiveFailures = 0;
    // Leaving the FM stream: a fresh non-FM queue, or a song that is
    // not part of the current FM queue, ends FM mode. next/previous
    // and queue-drawer taps stay inside the queue and keep it.
    if (_isPersonalFm &&
        !fromPersonalFm &&
        (newQueue != null || !_queue.any((s) => s.id == song.id))) {
      _isPersonalFm = false;
      _fmErrorBuilder = null;
    }
    final sessionId = ++_playSessionId;
    _autoSkipTimer?.cancel();
    _playbackErrorBuilder = null;

    if (newQueue != null) {
      _originalQueue = List.from(newQueue);
      if (_isShuffled) {
        _queue = List.from(newQueue)..shuffle();
        // Keep the explicitly chosen song at front when starting a fresh shuffled queue
        _queue.removeWhere((s) => s.id == song.id);
        _queue.insert(0, song);
        _currentIndex = 0;
      } else {
        _queue = List.from(newQueue);
        _currentIndex = index ?? _queue.indexWhere((s) => s.id == song.id);
      }
    } else if (!_queue.any((s) => s.id == song.id)) {
      _queue.add(song);
      _originalQueue.add(song);
      _currentIndex = _queue.length - 1;
    } else {
      _currentIndex = _queue.indexWhere((s) => s.id == song.id);
    }

    _currentSong = song;
    _triedUrls.clear();
    _snippetAttempts = 0;
    _isLoading = true;
    _currentAudioSpec = AudioQualitySpec.fromFallback(_soundQuality);
    positionNotifier.value = startAt ?? Duration.zero;
    durationNotifier.value = Duration(milliseconds: song.duration);
    _lyrics = _preloadedLyrics.remove(song.id) ?? const [];
    currentLyricIndexNotifier.value = -1;
    notifyListeners();

    _addToHistory(song);

    if (_lyrics.isEmpty) {
      _core.getLyric(song.id).then((lines) {
        if (sessionId == _playSessionId && _currentSong?.id == song.id) {
          _lyrics = lines;
          _updateLyricIndex(positionNotifier.value.inMilliseconds / 1000.0);
          notifyListeners();
        }
      });
    }

    try {
      // Never trust a preset song.url: persisted history/favorites
      // can carry a stale or trial-snippet URL. Resolve through the
      // candidate stream, probing each candidate's real duration so
      // an unflagged 5-second snippet is rejected before it plays.
      final preloaded = _preloadedUrls.remove(song.id);
      final ok = await _resolveAndPlay(song, sessionId,
          startAt: startAt, preloaded: preloaded);
      if (sessionId != _playSessionId) return;
      if (ok) {
        _consecutiveFailures = 0;
      } else {
        debugPrint('[Player] Failed to get playable URL for ${song.name}');
        _handlePlayFailed(song, sessionId);
      }
    } catch (e) {
      if (sessionId != _playSessionId) return;
      debugPrint('[Player] Play error: $e');
      _handlePlayFailed(song, sessionId);
    } finally {
      if (sessionId == _playSessionId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  void _handlePlayFailed(Song song, int sessionId) {
    if (sessionId != _playSessionId) return;
    _isPlaying = false;
    _consecutiveFailures++;
    final cap = _queue.length < _maxAutoSkips ? _queue.length : _maxAutoSkips;
    final willSkip = _queue.length > 1 && _consecutiveFailures < cap;
    _playbackErrorBuilder = willSkip
        ? () => S.noSourceSkipError(song.name)
        : () => S.noSourceError(song.name);
    notifyListeners();

    _autoSkipTimer?.cancel();
    if (willSkip) {
      _autoSkipTimer = Timer(const Duration(milliseconds: 1800), () {
        if (sessionId != _playSessionId) return;
        _playbackErrorBuilder = null;
        next(isAutoSkip: true);
      });
    }
  }

  void clearPlaybackError() {
    _playbackErrorBuilder = null;
    _autoSkipTimer?.cancel();
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    if (_currentSong == null) {
      if (_queue.isNotEmpty) {
        await playSong(_queue[0]);
      }
      return;
    }

    if (_isPlaying) {
      try {
        await _audio.pause();
      } catch (_) {}
      _isPlaying = false;
      notifyListeners();
    } else {
      try {
        await _audio.resume();
        _isPlaying = true;
        notifyListeners();
      } catch (_) {
        // No valid source loaded (e.g. previous play failed):
        // refetch and play from the current position instead of
        // leaving the UI stuck in a playing state.
        await playSong(_currentSong!, startAt: positionNotifier.value);
      }
    }
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (positionNotifier.value.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }

    int prevIndex = _currentIndex - 1;
    if (prevIndex < 0) {
      // FM head: restart the song instead of wrapping to the tail.
      if (_isPersonalFm) {
        await seek(Duration.zero);
        return;
      }
      prevIndex = _queue.length - 1;
    }
    _currentIndex = prevIndex;
    await playSong(_queue[_currentIndex]);
  }

  Future<void> next({bool isAutoSkip = false}) async {
    if (_queue.isEmpty) return;
    if (_isPersonalFm) {
      // Keep the stream fed ahead of the tail, and at the tail wait
      // for the refill instead of wrapping/repeat-off stopping.
      _maybeRefillFm();
      if (_currentIndex + 1 >= _queue.length) {
        final refilled = await _refillFm();
        if (!_isPersonalFm) return;
        if (!refilled || _currentIndex + 1 >= _queue.length) {
          _fmErrorBuilder = () => S.fmRefillFailed;
          await _audio.stop();
          _isPlaying = false;
          notifyListeners();
          return;
        }
      }
      _currentIndex += 1;
      _maybeRefillFm();
      await playSong(_queue[_currentIndex], isAutoSkip: isAutoSkip);
      return;
    }
    int nextIndex = _currentIndex + 1;
    if (nextIndex >= _queue.length) {
      if (_repeatMode == PlayRepeatMode.off) {
        await _audio.stop();
        _isPlaying = false;
        notifyListeners();
        return;
      }
      nextIndex = 0;
    }
    _currentIndex = nextIndex;
    await playSong(_queue[_currentIndex], isAutoSkip: isAutoSkip);
  }

  // --- Personal FM ---

  Future<bool>? _fmRefillFuture;

  /// 进入私人 FM:拉第一批并从头播放。已在 FM 中且队列还在时
  /// 不重新拉取(回到页面不打断当前歌曲),只清掉旧错误状态。
  Future<void> startPersonalFm() async {
    if (_isFmLoading) return;
    if (_isPersonalFm && _queue.isNotEmpty && _currentSong != null) {
      if (_fmErrorBuilder != null) {
        _fmErrorBuilder = null;
        notifyListeners();
      }
      _maybeRefillFm();
      return;
    }
    _isFmLoading = true;
    _fmErrorBuilder = null;
    notifyListeners();
    try {
      final songs = await _core.getPersonalFm();
      final seen = <int>{};
      final batch = songs
          .where((s) => seen.add(s.id) && !_fmTrashedIds.contains(s.id))
          .toList();
      if (batch.isEmpty) {
        throw Exception('personal_fm returned no usable songs');
      }
      _isPersonalFm = true;
      // FM is a sequential stream; a leftover shuffle would reorder
      // every refill batch.
      _isShuffled = false;
      _isFmLoading = false;
      notifyListeners();
      await playSong(batch.first,
          newQueue: batch, index: 0, fromPersonalFm: true);
      _maybeRefillFm();
    } catch (e) {
      debugPrint('[Player] startPersonalFm failed: $e');
      _isPersonalFm = false;
      _isFmLoading = false;
      _fmErrorBuilder = _userProfile == null
          ? () => S.fmLoginRequired
          : () => S.fmLoadFailed;
      notifyListeners();
    }
  }

  /// 剩余不超过 2 首时后台续拉一批追加到队尾。
  void _maybeRefillFm() {
    if (!_isPersonalFm || _isFmRefilling) return;
    final remaining = _queue.length - (_currentIndex + 1);
    if (remaining > 2) return;
    _refillFm();
  }

  /// Single-flight refill: next() at the tail awaits the same future
  /// a background _maybeRefillFm may already have started.
  Future<bool> _refillFm() {
    return _fmRefillFuture ??=
        _doRefillFm().whenComplete(() => _fmRefillFuture = null);
  }

  Future<bool> _doRefillFm() async {
    _isFmRefilling = true;
    try {
      // A batch can come back all duplicates/trashed; one retry
      // before giving up so the tail does not stall on a repeat.
      for (var attempt = 0; attempt < 2; attempt++) {
        final songs = await _core.getPersonalFm();
        if (!_isPersonalFm) return false;
        final known = _queue.map((s) => s.id).toSet();
        final fresh = songs
            .where((s) =>
                !known.contains(s.id) && !_fmTrashedIds.contains(s.id))
            .toList();
        if (fresh.isEmpty) continue;
        _queue.addAll(fresh);
        _originalQueue.addAll(fresh);
        _fmErrorBuilder = null;
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('[Player] FM refill failed: $e');
      return false;
    } finally {
      _isFmRefilling = false;
    }
  }

  /// 不喜欢当前 FM 歌曲:反馈垃圾桶、从队列移除并立即跳下一首;
  /// 队尾被移除时等续拉回来播第一首新歌。反馈失败不阻塞切歌。
  Future<void> trashCurrentFmSong() async {
    if (!_isPersonalFm || _currentSong == null) return;
    final song = _currentSong!;
    _fmTrashedIds.add(song.id);
    // Fire-and-forget: the skip must not wait on the network.
    _core.fmTrash(song.id);
    final idx = _queue.indexWhere((s) => s.id == song.id);
    if (idx >= 0) {
      _queue.removeAt(idx);
      _originalQueue.removeWhere((s) => s.id == song.id);
    }
    if (_queue.isEmpty) {
      _currentIndex = -1;
      _currentSong = null;
      await _audio.stop();
      _isPlaying = false;
      notifyListeners();
      final refilled = await _refillFm();
      if (!_isPersonalFm) return;
      if (refilled && _queue.isNotEmpty) {
        await playSong(_queue.first,
            newQueue: List.from(_queue), index: 0, fromPersonalFm: true);
        _maybeRefillFm();
      } else {
        _fmErrorBuilder = () => S.fmRefillFailed;
        notifyListeners();
      }
      return;
    }
    if (idx >= _queue.length) {
      // Trashed the tail song: wait for a refill and play the first
      // fresh song instead of replaying the previous one.
      final refilled = await _refillFm();
      if (!_isPersonalFm) return;
      if (!refilled || idx >= _queue.length) {
        _fmErrorBuilder = () => S.fmRefillFailed;
        await _audio.stop();
        _isPlaying = false;
        notifyListeners();
        return;
      }
    }
    final nextIdx = idx < 0 ? 0 : idx;
    _currentIndex = nextIdx;
    _maybeRefillFm();
    await playSong(_queue[nextIdx]);
  }

  Future<void> seek(Duration pos) async {
    positionNotifier.value = pos;
    _updateLyricIndex(pos.inMilliseconds / 1000.0);
    await _audio.seek(pos);
  }

  Future<void> setVolume(double vol) async {
    _volume = vol.clamp(0.0, 1.0);
    if (_volume > 0) {
      _lastVolume = _volume;
    }
    await _audio.setVolume(_volume);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('glmusic_volume', _volume);
    } catch (_) {}
  }

  Future<void> applyTemporaryFadeGain(double effectiveGain) async {
    await _audio.setEffectiveGain(effectiveGain);
  }

  void toggleMute() {
    if (_volume > 0) {
      _lastVolume = _volume;
      setVolume(0.0);
    } else {
      setVolume(_lastVolume > 0 ? _lastVolume : 0.8);
    }
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _queue.length ||
        newIndex < 0 ||
        newIndex >= _queue.length) {
      return;
    }
    final song = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, song);

    final origIdx = _originalQueue.indexWhere((s) => s.id == song.id);
    if (origIdx >= 0) {
      final origSong = _originalQueue.removeAt(origIdx);
      final newOrigIdx = newIndex.clamp(0, _originalQueue.length);
      _originalQueue.insert(newOrigIdx, origSong);
    }

    if (_currentSong != null) {
      _currentIndex = _queue.indexWhere((s) => s.id == _currentSong!.id);
    }
    notifyListeners();
  }

  void playNext(Song song) {
    if (_queue.isEmpty || _currentIndex < 0) {
      playSong(song);
      return;
    }
    _queue.removeWhere((s) => s.id == song.id);
    _originalQueue.removeWhere((s) => s.id == song.id);
    final insertIdx = (_currentIndex + 1).clamp(0, _queue.length);
    _queue.insert(insertIdx, song);
    _originalQueue.insert(insertIdx.clamp(0, _originalQueue.length), song);
    if (_currentSong != null) {
      _currentIndex = _queue.indexWhere((s) => s.id == _currentSong!.id);
    }
    notifyListeners();
  }

  void addToQueue(Song song) {
    if (!_queue.any((s) => s.id == song.id)) {
      _queue.add(song);
      _originalQueue.add(song);
      notifyListeners();
    }
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= _queue.length) return;
    final removed = _queue.removeAt(index);
    _originalQueue.removeWhere((s) => s.id == removed.id);
    if (index < _currentIndex) {
      _currentIndex--;
    } else if (index == _currentIndex) {
      if (_queue.isNotEmpty) {
        final newIndex = index < _queue.length ? index : 0;
        _currentIndex = newIndex;
        playSong(_queue[_currentIndex]);
      } else {
        _currentSong = null;
        _currentIndex = -1;
        _audio.stop();
        _isPlaying = false;
      }
    }
    notifyListeners();
  }

  void clearQueue() {
    if (_currentSong != null) {
      _queue = [_currentSong!];
      _originalQueue = [_currentSong!];
      _currentIndex = 0;
    } else {
      _queue.clear();
      _originalQueue.clear();
      _currentIndex = -1;
    }
    notifyListeners();
  }

  void setSoundQuality(SoundQuality quality) {
    if (_soundQuality == quality) return;
    _soundQuality = quality;
    _preloadedUrls.clear();
    notifyListeners();
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setString('glmusic_sound_quality', quality.code))
        .catchError((_) => false);

    if (_currentSong != null && _isPlaying) {
      final pos = positionNotifier.value;
      playSong(_currentSong!, startAt: pos);
    }
  }

  void cycleRepeat() {
    switch (_repeatMode) {
      case PlayRepeatMode.all:
        _repeatMode = PlayRepeatMode.one;
        break;
      case PlayRepeatMode.one:
        _repeatMode = PlayRepeatMode.off;
        break;
      case PlayRepeatMode.off:
        _repeatMode = PlayRepeatMode.all;
        break;
    }
    notifyListeners();
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setString('glmusic_repeat_mode', _repeatMode.name))
        .catchError((_) => false);
  }

  void toggleShuffle() {
    // FM batches arrive in stream order; shuffling would scramble
    // the refill sequence.
    if (_isPersonalFm) return;
    _isShuffled = !_isShuffled;
    if (_isShuffled) {
      final current = _currentSong;
      _queue = List.from(_originalQueue)..shuffle();
      if (current != null) {
        _queue.removeWhere((s) => s.id == current.id);
        _queue.insert(0, current);
        _currentIndex = 0;
      }
    } else {
      final current = _currentSong;
      _queue = List.from(_originalQueue);
      if (current != null) {
        _currentIndex = _queue.indexWhere((s) => s.id == current.id);
      }
    }
    notifyListeners();
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setBool('glmusic_is_shuffled', _isShuffled))
        .catchError((_) => false);
  }

  Future<void> toggleLike(Song song) async {
    final isLiked = _likedSongIds.contains(song.id);
    if (isLiked) {
      _likedSongIds.remove(song.id);
      _favorites.removeWhere((s) => s.id == song.id);
    } else {
      _likedSongIds.add(song.id);
      _favorites.removeWhere((s) => s.id == song.id);
      _favorites.insert(0, song);
    }
    notifyListeners();

    try {
      await _core.likeSong(song.id, like: !isLiked);
      await _core.saveFavorites(_favorites);
    } catch (_) {}
  }

  void _addToHistory(Song song) {
    _history.removeWhere((s) => s.id == song.id);
    _history.insert(0, song);
    if (_history.length > 200) {
      _history = _history.sublist(0, 200);
    }
    _core.saveHistory(_history);
  }

  void clearHistory() {
    _history.clear();
    _core.saveHistory([]);
    notifyListeners();
  }

  void toggleLyrics([bool? show]) {
    final next = show ?? !_isShowingLyrics;
    if (_isShowingLyrics == next) return;
    _isShowingLyrics = next;
    notifyListeners();
  }

  void toggleQueue([bool? show]) {
    final next = show ?? !_isShowingQueue;
    if (_isShowingQueue == next) return;
    _isShowingQueue = next;
    notifyListeners();
  }

  void navigateTo(String route, {int? id, String? title, dynamic meta}) {
    final dest = NavDestination(route, id: id, title: title, meta: meta);
    if (dest == currentNav) return;
    if (_navIndex < _navStack.length - 1) {
      _navStack.removeRange(_navIndex + 1, _navStack.length);
    }
    _navStack.add(dest);
    _navIndex = _navStack.length - 1;
    notifyListeners();
  }

  void navigateBack() {
    if (canGoBack) {
      _navIndex--;
      notifyListeners();
    }
  }

  void navigateForward() {
    if (canGoForward) {
      _navIndex++;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _autoSkipTimer?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _completeSub?.cancel();
    positionNotifier.dispose();
    durationNotifier.dispose();
    currentLyricIndexNotifier.dispose();
    super.dispose();
  }
}
