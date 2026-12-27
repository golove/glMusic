import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/music.dart';
import 'api_cache.dart';
import 'lyrics_parser.dart';
import '../l10n/app_strings.dart';
import '../providers/source_settings_provider.dart';
import 'lx_source_runner.dart';

class RustCoreService {
  static final RustCoreService _instance = RustCoreService._internal();
  factory RustCoreService() => _instance;
  RustCoreService._internal();

  static const String _host = '127.0.0.1';
  static const int _port = 19980;
  static const String baseUrl = 'http://$_host:$_port/api';
  static const Duration _timeout = Duration(seconds: 10);

  final http.Client _http = http.Client();
  final ApiCache cache = ApiCache(maxEntries: 240);

  Process? _coreProcess;
  bool _isInitialized = false;
  Future<void>? _initFuture;

  Future<void> init() {
    if (_isInitialized) return Future.value();
    // Single-flight: concurrent callers share one startup attempt so
    // we never spawn duplicate core processes.
    return _initFuture ??= _doInit().whenComplete(() => _initFuture = null);
  }

  // Must match the version string in rust/src/main.rs /api/ping.
  // A core already listening on the port with any other version is
  // a stale binary from a previous build (seen 2026-12-18: the app
  // bundle still carried a 2026-11-09 core, so every Rust fix was
  // silently inert). Replace it instead of reusing it.
  static const String _expectedCoreVersion = '0.2.1-20261218';

  Future<void> _doInit() async {
    final version = await _pingVersion();
    if (version == null) {
      await _startCoreProcess();
    } else if (version != _expectedCoreVersion) {
      debugPrint('[RustCore] stale core on port $_port '
          '(version=$version, expected $_expectedCoreVersion), replacing');
      await _stopStaleCore();
      await _startCoreProcess();
    } else {
      debugPrint('[RustCore] reusing core version=$version');
    }
    _isInitialized = true;
  }

  Future<String?> _pingVersion() async {
    try {
      final response = await _http
          .get(Uri.parse('$baseUrl/ping'))
          .timeout(const Duration(milliseconds: 800));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      return (json['version'] ?? '').toString();
    } catch (_) {
      return null;
    }
  }

  Future<void> _stopStaleCore() async {
    // New cores expose /api/shutdown; older ones do not, so fall back
    // to pkill by exact binary name (never matches the Flutter app
    // itself, whose process is `glmusic`, not `glmusic-core`).
    try {
      await _http
          .post(Uri.parse('$baseUrl/shutdown'))
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    for (var i = 0; i < 10; i++) {
      await Future.delayed(const Duration(milliseconds: 200));
      if (await _pingVersion() == null) return;
    }
    if (!Platform.isWindows) {
      try {
        await Process.run('pkill', ['-f', 'glmusic-core']);
      } catch (e) {
        debugPrint('[RustCore] pkill stale core failed: $e');
      }
    }
    for (var i = 0; i < 15; i++) {
      await Future.delayed(const Duration(milliseconds: 200));
      if (await _pingVersion() == null) return;
    }
    debugPrint('[RustCore] WARNING: stale core still on port $_port');
  }

  Future<bool> ping(
      {Duration timeout = const Duration(milliseconds: 800)}) async {
    try {
      final response =
          await _http.get(Uri.parse('$baseUrl/ping')).timeout(timeout);
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<void> _startCoreProcess() async {
    final execDir = File(Platform.resolvedExecutable).parent.path;
    final List<String> candidatePaths = [
      if (Platform.isWindows) ...[
        '$execDir/glmusic-core.exe',
        '$execDir/data/glmusic-core.exe',
        'rust/target/release/glmusic-core.exe',
        'rust/target/debug/glmusic-core.exe',
        '../rust/target/release/glmusic-core.exe',
      ] else if (Platform.isMacOS) ...[
        '$execDir/glmusic-core',
        '$execDir/../Resources/glmusic-core',
        'rust/target/release/glmusic-core',
        'rust/target/debug/glmusic-core',
        '../rust/target/release/glmusic-core',
      ] else ...[
        '$execDir/glmusic-core',
        'rust/target/release/glmusic-core',
      ],
    ];

    // Pick the NEWEST candidate by mtime, not the first existing:
    // the Debug app bundle can carry a months-old core while a fresh
    // `cargo build` sits in rust/target/debug (2026-12-18 incident).
    String? foundPath;
    DateTime? foundModified;
    for (final p in candidatePaths) {
      final f = File(p);
      if (!f.existsSync()) continue;
      final modified = f.statSync().modified;
      debugPrint('[RustCore] candidate $p modified=$modified');
      if (foundModified == null || modified.isAfter(foundModified)) {
        foundPath = p;
        foundModified = modified;
      }
    }

    if (foundPath != null) {
      try {
        debugPrint('[RustCore] Starting process: $foundPath');
        _coreProcess = await Process.start(foundPath, [], environment: {
          'PORT': '$_port',
        });
        _coreProcess!.stdout.transform(utf8.decoder).listen((data) {
          debugPrint('[glmusic-core stdout] $data');
        });
        _coreProcess!.stderr.transform(utf8.decoder).listen((data) {
          debugPrint('[glmusic-core stderr] $data');
        });

        // Bounded wait (~6s worst case): short ping timeout so a
        // half-dead process on the port cannot stall startup.
        for (int i = 0; i < 20; i++) {
          await Future.delayed(const Duration(milliseconds: 200));
          if (await ping(timeout: const Duration(milliseconds: 300))) {
            debugPrint('[RustCore] Core process is up and running on port $_port!');
            return;
          }
        }
      } catch (e) {
        debugPrint('[RustCore] Failed to start $foundPath: $e');
      }
    } else {
      debugPrint(
        '[RustCore] glmusic-core binary not found in candidates, assuming external daemon or dev server.',
      );
    }
  }

  void dispose() {
    _coreProcess?.kill();
    _coreProcess = null;
    _http.close();
  }

  void invalidateUserCaches() {
    cache.invalidate('daily_songs');
    cache.invalidate('banners');
    cache.invalidatePrefix('personalized_');
    cache.invalidatePrefix('user_playlists_');
    cache.invalidatePrefix('likelist_');
  }

  // --- HTTP helpers ---

  Future<dynamic> _get(String path,
      [Map<String, dynamic>? queryParams, Duration? timeout]) async {
    final uri = Uri.parse('$baseUrl$path').replace(
      queryParameters: queryParams?.map((k, v) => MapEntry(k, v.toString())),
    );
    final res = await _http.get(uri).timeout(timeout ?? _timeout);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return jsonDecode(utf8.decode(res.bodyBytes));
    }
    throw Exception('API error ${res.statusCode}: ${res.body}');
  }

  Future<dynamic> _post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParams,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(
      queryParameters: queryParams?.map((k, v) => MapEntry(k, v.toString())),
    );
    final res = await _http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: body != null ? jsonEncode(body) : null,
        )
        .timeout(_timeout);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return jsonDecode(utf8.decode(res.bodyBytes));
    }
    throw Exception('API error ${res.statusCode}: ${res.body}');
  }

  // --- Discovery & Home ---

  Future<List<BannerItem>> getBanners() {
    return cache.getOrFetch('banners', () async {
      final json = await _get('/banner');
      final list = (json['banners'] ?? []) as List<dynamic>;
      return list
          .map((b) => BannerItem.fromJson(b as Map<String, dynamic>))
          .toList();
    });
  }

  Future<List<Playlist>> getPersonalizedPlaylists({int limit = 10}) {
    return cache.getOrFetch('personalized_pl_$limit', () async {
      final json = await _get('/personalized', {'limit': limit});
      final list = (json['result'] ?? []) as List<dynamic>;
      return list
          .map((p) => Playlist.fromJson(p as Map<String, dynamic>))
          .toList();
    });
  }

  Future<List<Song>> getPersonalizedNewsongs({int limit = 12}) {
    return cache.getOrFetch('personalized_ns_$limit', () async {
      final json = await _get('/personalized/newsong', {'limit': limit});
      final list = (json['result'] ?? []) as List<dynamic>;
      return list.map((item) {
        final songData = (item['song'] ?? item) as Map<String, dynamic>;
        return Song.fromRaw(songData);
      }).toList();
    });
  }

  Future<List<Song>> getDailyRecommendSongs() {
    return cache.getOrFetch('daily_songs', () async {
      final json = await _get('/recommend/songs');
      final data = json['data'] ?? json;
      final dailySongs =
          (data['dailySongs'] ?? data['recommend'] ?? []) as List<dynamic>;
      return dailySongs
          .map((s) => Song.fromRaw(s as Map<String, dynamic>))
          .toList();
    });
  }

  // --- Personal FM (login required) ---

  /// 拉一批私人 FM 歌曲。每次调用返回新的一批,不走缓存;
  /// 接近队尾时由 PlayerProvider 反复调用续拉。未登录/接口
  /// 异常时抛错(code 非 200 或 data 为空),由上层展示状态。
  Future<List<Song>> getPersonalFm() async {
    final json = await _get('/personal_fm');
    final code = (json['code'] as num?)?.toInt() ?? 0;
    final list = (json['data'] ?? []) as List<dynamic>;
    if (code != 200 || list.isEmpty) {
      throw Exception('personal_fm failed: code=$code');
    }
    return list
        .map((s) => Song.fromRaw(s as Map<String, dynamic>))
        .where((s) => s.id > 0)
        .toList();
  }

  /// 私人 FM 不喜欢:丢进垃圾桶减少此类推荐。失败不阻塞切歌,
  /// 与 likeSong 一致只返回是否成功。
  Future<bool> fmTrash(int id) async {
    try {
      final json = await _post('/fm_trash', queryParams: {'id': id});
      return json['code'] == 200;
    } catch (e) {
      debugPrint('fmTrash error: $e');
      return false;
    }
  }

  Future<List<Playlist>> getToplists() {
    return cache.getOrFetch('toplists', () async {
      final json = await _get('/toplist');
      final list = (json['list'] ?? []) as List<dynamic>;
      return list
          .map((p) => Playlist.fromJson(p as Map<String, dynamic>))
          .toList();
    });
  }

  Future<List<Album>> getNewAlbums({int limit = 30}) {
    return cache.getOrFetch('new_albums_$limit', () async {
      final json = await _get('/album/new', {'limit': limit});
      final list = (json['albums'] ?? []) as List<dynamic>;
      return list
          .map((a) => Album.fromJson(a as Map<String, dynamic>))
          .toList();
    });
  }

  Future<List<Artist>> getTopArtists({int limit = 30}) {
    return cache.getOrFetch('top_artists_$limit', () async {
      final json = await _get('/top/artists', {'limit': limit});
      final list = (json['artists'] ?? []) as List<dynamic>;
      return list
          .map((a) => Artist.fromJson(a as Map<String, dynamic>))
          .toList();
    });
  }

  Future<List<Playlist>> getTopPlaylists({
    String cat = '全部',
    int limit = 30,
    int offset = 0,
  }) {
    return cache.getOrFetch('top_pl_${cat}_${limit}_$offset', () async {
      final json = await _get('/top/playlist', {
        'cat': cat,
        'limit': limit,
        'offset': offset,
      });
      final list = (json['playlists'] ?? []) as List<dynamic>;
      return list
          .map((p) => Playlist.fromJson(p as Map<String, dynamic>))
          .toList();
    });
  }

  Future<(Playlist, List<Song>)> getPlaylistDetail(int id) {
    return cache.getOrFetch('playlist_detail_$id', () async {
      final json = await _get('/playlist/detail', {'id': id});
      final playlistRaw = (json['playlist'] ?? {}) as Map<String, dynamic>;
      final playlist = Playlist.fromJson(playlistRaw);

      final trackList = (playlistRaw['tracks'] ?? []) as List<dynamic>;
      List<Song> songs = trackList
          .map((t) => Song.fromRaw(t as Map<String, dynamic>))
          .toList();

      if (songs.isEmpty) {
        final tracksJson = await _get(
          '/playlist/tracks',
          {'id': id, 'limit': 100, 'offset': 0},
        );
        final songsRaw = (tracksJson['songs'] ?? []) as List<dynamic>;
        songs = songsRaw
            .map((s) => Song.fromRaw(s as Map<String, dynamic>))
            .toList();
      }

      return (playlist, songs);
    });
  }

  Future<(Album, List<Song>)> getAlbum(int id) {
    return cache.getOrFetch('album_$id', () async {
      final json = await _get('/album', {'id': id});
      final albumRaw = (json['album'] ?? {}) as Map<String, dynamic>;
      final album = Album.fromJson(albumRaw);
      final songsRaw = (json['songs'] ?? []) as List<dynamic>;
      final songs = songsRaw
          .map((s) => Song.fromRaw(s as Map<String, dynamic>))
          .toList();
      return (album, songs);
    });
  }

  Future<List<Song>> getSongDetail(List<int> ids) async {
    if (ids.isEmpty) return [];
    try {
      final json = await _get('/song/detail', {'ids': ids.join(',')});
      final songsRaw = (json['songs'] ?? []) as List<dynamic>;
      return songsRaw
          .map((s) => Song.fromRaw(s as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('getSongDetail error: $e');
      return [];
    }
  }

  Future<(String?, AudioQualitySpec?)> getSongUrlWithSpec(
    int id, {
    SoundQuality quality = SoundQuality.exhigh,
    String? name,
    String? artist,
    int? duration,
  }) async {
    (String?, AudioQualitySpec?)? trialFallback;
    await for (final candidate in songUrlCandidates(
      id,
      quality: quality,
      name: name,
      artist: artist,
      duration: duration,
    )) {
      if (!candidate.$3) return (candidate.$1, candidate.$2);
      trialFallback ??= (candidate.$1, candidate.$2);
    }
    if (trialFallback != null) return trialFallback;
    return (null, null);
  }

  /// Lazily yields playable-URL candidates aligned with macOS glMusic:
  /// 1. Official NetEase songUrlV1 (+ legacy 320k fallback when empty)
  /// 2. User-ordered unblock queue when autoUnblock is enabled
  ///    (Custom JS/Service -> 七零喵 -> GD 音乐台 -> 酷我直连 -> oiapi 酷我),
  ///    retrying at 320 when higher quality fails
  /// 3. Standard quality retry (official + 128k fallback) when requested quality != standard
  ///
  /// Callers (PlayerProvider / DownloadProvider) probe actual audio duration
  /// (>= 80% of expected duration) and move on to the next candidate on snippets.
  /// Each candidate is (url, spec, isTrialFlagged, sourceLabel).
  Stream<(String, AudioQualitySpec?, bool, String)> songUrlCandidates(
    int id, {
    SoundQuality quality = SoundQuality.exhigh,
    String? name,
    String? artist,
    int? duration,
    Set<String> excludeUrls = const {},
  }) async* {
    final seen = <String>{...excludeUrls};
    final sourceSettings = SourceSettingsProvider();
    await sourceSettings.ready;

    final core = await _fetchSongUrlFromCore(
      id,
      quality: quality,
      name: name,
      artist: artist,
      duration: duration,
      unblock: false,
    );
    if (core.$1 != null && isPlayableRemoteUrl(core.$1!)) {
      final normalized = normalizeAudioUrl(core.$1!);
      if (seen.add(normalized)) {
        debugPrint('[Candidates] core/${quality.code} host=${Uri.tryParse(normalized)?.host} trial=${core.$3}');
        yield (normalized, core.$2, core.$3, 'core/${quality.code}');
      }
    }

    final target = switch (quality) {
      SoundQuality.standard => '128',
      SoundQuality.exhigh => '320',
      SoundQuality.lossless => 'flac',
      SoundQuality.hires => '999',
    };
    final qualitiesToTry = <String>{target, '320'};

    // Unblock sources follow the 音源设置 queue (order + enabled),
    // and are skipped entirely when auto-unblock is off.
    if (sourceSettings.autoUnblock) {
      for (final source in sourceSettings.sources) {
        if (!source.enabled) continue;
        if (source.id == SourceSettingsProvider.builtInQlmId) {
          final url = await _tryServerMatch(id, base: source.url);
          if (url != null && isPlayableRemoteUrl(url)) {
            final normalized = normalizeAudioUrl(url);
            if (seen.add(normalized)) {
              debugPrint('[Candidates] qlm host=${Uri.tryParse(normalized)?.host}');
              yield (normalized, AudioQualitySpec.fromFallback(quality), false, 'qlm');
            }
          }
        } else if (source.id == 'gd') {
          for (final br in qualitiesToTry) {
            final url = await _tryGdDirectBr(id, br, base: source.url);
            if (url != null && isPlayableRemoteUrl(url)) {
              final normalized = normalizeAudioUrl(url);
              if (seen.add(normalized)) {
                debugPrint('[Candidates] gd/$br host=${Uri.tryParse(normalized)?.host}');
                yield (normalized, AudioQualitySpec.fromFallback(quality), false, 'gd/$br');
              }
            }
          }
        } else if (source.kind == 'service') {
          final lowerUrl = source.url.toLowerCase();
          if (lowerUrl.contains('/song/url/match') && !source.url.contains('{id}')) {
            final url = await _tryServerMatch(id, base: source.url);
            if (url != null && isPlayableRemoteUrl(url)) {
              final normalized = normalizeAudioUrl(url);
              if (seen.add(normalized)) {
                debugPrint('[Candidates] ${source.id} host=${Uri.tryParse(normalized)?.host}');
                yield (normalized, AudioQualitySpec.fromFallback(quality), false, source.id);
              }
            }
          } else {
            var yieldedAny = false;
            for (final br in qualitiesToTry) {
              final url = await _tryCustomService(id, source.url, br);
              if (url != null && isPlayableRemoteUrl(url)) {
                final normalized = normalizeAudioUrl(url);
                if (seen.add(normalized)) {
                  yieldedAny = true;
                  debugPrint('[Candidates] ${source.id}/$br host=${Uri.tryParse(normalized)?.host}');
                  yield (normalized, AudioQualitySpec.fromFallback(quality), false, '${source.id}/$br');
                }
              }
            }
            if (!yieldedAny &&
                !source.url.contains('{id}') &&
                !source.url.contains('?') &&
                !lowerUrl.endsWith('.php')) {
              final url = await _tryServerMatch(id, base: source.url);
              if (url != null && isPlayableRemoteUrl(url)) {
                final normalized = normalizeAudioUrl(url);
                if (seen.add(normalized)) {
                  debugPrint('[Candidates] ${source.id}/match host=${Uri.tryParse(normalized)?.host}');
                  yield (normalized, AudioQualitySpec.fromFallback(quality), false, '${source.id}/match');
                }
              }
            }
          }
        } else if (source.id == 'kuwo' && name != null && name.isNotEmpty) {
          var url = await _tryKuwoDirect(name, artist ?? '', duration ?? 0, quality);
          if (url == null && quality != SoundQuality.exhigh) {
            url = await _tryKuwoDirect(name, artist ?? '', duration ?? 0, SoundQuality.exhigh);
          }
          if (url != null && isPlayableRemoteUrl(url)) {
            final normalized = normalizeAudioUrl(url);
            if (seen.add(normalized)) {
              debugPrint('[Candidates] kuwo host=${Uri.tryParse(normalized)?.host}');
              yield (normalized, AudioQualitySpec.fromFallback(quality), false, 'kuwo');
            }
          }
        } else if (source.id == 'oiapi' && name != null && name.isNotEmpty) {
          final url = await _tryOiapiDirect(name, artist ?? '', duration ?? 0, quality);
          if (url != null && isPlayableRemoteUrl(url)) {
            final normalized = normalizeAudioUrl(url);
            if (seen.add(normalized)) {
              debugPrint('[Candidates] oiapi host=${Uri.tryParse(normalized)?.host}');
              yield (normalized, AudioQualitySpec.fromFallback(quality), false, 'oiapi');
            }
          }
        } else if (source.kind == 'js') {
          final targetLx = switch (quality) {
            SoundQuality.standard => '128k',
            SoundQuality.exhigh => '320k',
            SoundQuality.lossless => 'flac',
            SoundQuality.hires => 'flac24bit',
          };
          var url = await LxSourceRunner.resolve(
            scriptUrl: source.url,
            songId: id,
            name: name ?? '',
            artist: artist ?? '',
            durationSeconds: duration ?? 0,
            qualityType: targetLx,
          );
          if (url == null && targetLx != '320k') {
            url = await LxSourceRunner.resolve(
              scriptUrl: source.url,
              songId: id,
              name: name ?? '',
              artist: artist ?? '',
              durationSeconds: duration ?? 0,
              qualityType: '320k',
            );
          }
          if (url != null && isPlayableRemoteUrl(url)) {
            final normalized = normalizeAudioUrl(url);
            if (seen.add(normalized)) {
              debugPrint('[Candidates] js/${source.name} host=${Uri.tryParse(normalized)?.host}');
              yield (normalized, AudioQualitySpec.fromFallback(quality), false, 'js/${source.name}');
            }
          }
        }
      }
    }

    if (quality != SoundQuality.standard) {
      final standard = await _fetchSongUrlFromCore(
        id,
        quality: SoundQuality.standard,
        name: name,
        artist: artist,
        duration: duration,
        unblock: false,
      );
      if (standard.$1 != null && isPlayableRemoteUrl(standard.$1!)) {
        final normalized = normalizeAudioUrl(standard.$1!);
        if (seen.add(normalized)) {
          debugPrint('[Candidates] core/standard host=${Uri.tryParse(normalized)?.host} trial=${standard.$3}');
          yield (normalized, standard.$2, standard.$3, 'core/standard');
        }
      }

      if (sourceSettings.autoUnblock) {
        for (final source in sourceSettings.sources) {
          if (!source.enabled) continue;
          if (source.id == 'gd') {
            final url = await _tryGdDirectBr(id, '128', base: source.url);
            if (url != null && isPlayableRemoteUrl(url)) {
              final normalized = normalizeAudioUrl(url);
              if (seen.add(normalized)) {
                debugPrint('[Candidates] gd/128 host=${Uri.tryParse(normalized)?.host}');
                yield (normalized, AudioQualitySpec.fromFallback(SoundQuality.standard), false, 'gd/128');
              }
            }
          }
        }
      }
    }
  }

  static bool isPlayableRemoteUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
  }

  static String normalizeAudioUrl(String raw) {
    final trimmed = raw.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.scheme.toLowerCase() == 'http') {
      final host = uri.host.toLowerCase();
      if (host.endsWith('.music.126.net') || host == 'music.126.net') {
        return trimmed.replaceFirst('http://', 'https://');
      }
    }
    return trimmed;
  }

  /// Returns (url, spec, isTrialSnippet). A snippet URL is reported
  /// separately so callers can try unblock sources before using it.
  Future<(String?, AudioQualitySpec?, bool)> _fetchSongUrlFromCore(
    int id, {
    required SoundQuality quality,
    String? name,
    String? artist,
    int? duration,
    bool unblock = false,
  }) async {
    try {
      final params = <String, dynamic>{
        'id': id,
        'level': quality.code,
        'unblock': unblock ? 'true' : 'false',
      };
      if (name != null && name.isNotEmpty) params['name'] = name;
      if (artist != null && artist.isNotEmpty) params['artist'] = artist;
      if (duration != null && duration > 0) params['duration'] = duration;

      final json = await _get(
        '/song/url',
        params,
        const Duration(seconds: 60),
      );
      final data = (json['data'] ?? []) as List<dynamic>;
      if (data.isNotEmpty) {
        final item = data[0] as Map<String, dynamic>;
        final url = item['url'] as String?;
        if (url != null && url.isNotEmpty) {
          final spec = AudioQualitySpec.fromUrlData(item, quality);
          // Trial detection synced with macOS (freeTrialInfo != nil || remainTime > 0)
          // plus 80% duration sanity check when audio length is reported.
          final remainTime =
              (item['freeTimeTrialPrivilege']?['remainTime'] as num?)
                      ?.toDouble() ??
                  0;
          final audioMs = (item['time'] as num?)?.toInt() ?? 0;
          final isSnippet = spec.isTrial ||
              item['freeTrialInfo'] != null ||
              remainTime > 0 ||
              (duration != null &&
                  duration > 60 &&
                  audioMs > 0 &&
                  audioMs < duration * 1000 * 0.8);
          if (isSnippet) {
            debugPrint(
              '[RustCore] trial snippet detected for $id '
              '(remainTime=$remainTime, audioMs=$audioMs, '
              'songSec=$duration), trying unblock',
            );
          }
          return (url, spec, isSnippet);
        }
      }
      return (null, null, false);
    } catch (e) {
      debugPrint('getSongUrlWithSpec error: $e');
      return (null, null, false);
    }
  }

  /// Queries a NeteaseCloudMusicApi-compatible `/song/url/match` endpoint
  /// (e.g. built-in 七零喵 `https://api.qlm.org.cn`).
  Future<String?> _tryServerMatch(int id, {required String base}) async {
    try {
      final trimmed = base.trim().replaceAll(RegExp(r'/+$'), '');
      if (trimmed.isEmpty) return null;
      final endpoint = trimmed.toLowerCase().contains('/song/url/match')
          ? '$trimmed${trimmed.contains('?') ? '&' : '?'}id=$id'
          : '$trimmed/song/url/match?id=$id';
      final uri = Uri.parse(endpoint);
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        debugPrint('[ServerMatch] HTTP ${res.statusCode} $endpoint');
        return null;
      }
      return _extractUrlFromResponse(utf8.decode(res.bodyBytes));
    } catch (e) {
      debugPrint('[ServerMatch] error: $e');
      return null;
    }
  }

  Future<String?> _tryCustomService(int id, String rawBase, String br) async {
    try {
      final base = rawBase.trim();
      if (base.isEmpty) return null;
      final String targetUrl;
      if (base.contains('{id}')) {
        targetUrl = base
            .replaceAll('{id}', '$id')
            .replaceAll('{quality}', br)
            .replaceAll('{br}', br);
      } else if (base.toLowerCase().contains('/song/url/ncmget')) {
        final clean = base.replaceAll(RegExp(r'/+$'), '');
        final sep = clean.contains('?') ? '&' : '?';
        targetUrl = '$clean${sep}id=$id&br=$br';
      } else {
        final sep = base.contains('?') ? '&' : '?';
        targetUrl = '$base${sep}types=url&id=$id&br=$br';
      }
      final res = await _http.get(Uri.parse(targetUrl)).timeout(const Duration(seconds: 8));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      return _extractUrlFromResponse(utf8.decode(res.bodyBytes));
    } catch (e) {
      debugPrint('[CustomService] error: $e');
      return null;
    }
  }

  static String? _extractUrlFromResponse(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    try {
      final json = jsonDecode(trimmed);
      if (json is Map<String, dynamic>) {
        final data = json['data'];
        final proxy = (json['proxyUrl'] as String?) ??
            (data is Map<String, dynamic> ? data['proxyUrl'] as String? : null);
        if (proxy != null && isPlayableRemoteUrl(proxy)) {
          return proxy.trim();
        }
        final url = (data is String ? data : null) ??
            (data is Map<String, dynamic> ? data['url'] as String? : null) ??
            (json['url'] as String?);
        if (url != null && isPlayableRemoteUrl(url)) {
          return url.trim();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _tryGdDirectBr(int id, String br, {String? base}) async {
    try {
      final uri = Uri.parse(
        '${base ?? 'https://music-api.gdstudio.xyz/api.php'}?types=url&id=$id&br=$br',
      );
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        debugPrint('[GD] br=$br HTTP ${res.statusCode}');
        return null;
      }
      return _extractUrlFromResponse(utf8.decode(res.bodyBytes));
    } catch (e) {
      debugPrint('GD direct fallback error br=$br: $e');
    }
    return null;
  }

  // --- Dart-side Kuwo unblock (port of rust/src/unblock.rs) ---
  // Needed immediately because the running core binary predates the
  // GD-first ordering, and GD itself can be down.

  static const _negativeKeywords = [
    '翻唱', 'cover', '伴奏', 'ktv', '片段', '试听', '截取', '剪辑',
    'dj', '慢摇', '电音', 'remix', '3d', '环绕', '变速', '变调',
    '女声版', '男声版', '儿童版', '纯音乐', '铃声', '抖音',
  ];

  String _cleanText(String s) {
    final out = StringBuffer();
    var depth = 0;
    for (final rune in s.runes) {
      final c = String.fromCharCode(rune);
      if ('(（[【{<《'.contains(c)) {
        depth++;
      } else if (')）]】}>》'.contains(c)) {
        if (depth > 0) depth--;
      } else if (depth == 0 &&
          RegExp(r'[a-zA-Z0-9\u4e00-\u9fa5]').hasMatch(c)) {
        out.write(c.toLowerCase());
      }
    }
    return out.toString();
  }

  bool _isKuwoMatch(String candTitle, String candArtist, int candDurSec,
      String title, String artist, int targetDurSec) {
    final lowerTitle = candTitle.toLowerCase();
    final lowerArtist = candArtist.toLowerCase();
    for (final kw in _negativeKeywords) {
      if (lowerTitle.contains(kw) || lowerArtist.contains(kw)) return false;
    }
    final candArtistClean = _cleanText(candArtist);
    final targetArtistClean = _cleanText(artist);
    if (targetArtistClean.isNotEmpty && candArtistClean.isNotEmpty &&
        !candArtistClean.contains(targetArtistClean) &&
        !targetArtistClean.contains(candArtistClean)) {
      return false;
    }
    final candTitleClean = _cleanText(candTitle);
    final targetTitleClean = _cleanText(title);
    if (targetTitleClean.isNotEmpty && candTitleClean.isNotEmpty &&
        candTitleClean != targetTitleClean &&
        !candTitleClean.startsWith(targetTitleClean) &&
        !targetTitleClean.startsWith(candTitleClean)) {
      return false;
    }
    if (targetDurSec > 0 && candDurSec > 0 &&
        (candDurSec - targetDurSec).abs() > 15) {
      return false;
    }
    return true;
  }

  Future<String?> _resolveKuwoRid(String rid, SoundQuality quality) async {
    final cleanRid = rid.replaceFirst('MUSIC_', '');
    final br = switch (quality) {
      SoundQuality.lossless || SoundQuality.hires => '2000kflac',
      SoundQuality.standard => '128kmp3',
      SoundQuality.exhigh => '320kmp3',
    };
    try {
      final uri = Uri.parse(
          'http://nmobi.kuwo.cn/mobi.s?f=web&user=0&source=kwplayerhd_ar_1.1.4.5_tianbao_T1A_qirui.apk&type=convert_url_with_sign&rid=$cleanRid&br=$br');
      final res = await _http.get(uri, headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
      }).timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes));
        final url = json['data']?['url'] as String?;
        if (url != null && url.startsWith('http')) return url;
      }
    } catch (e) {
      debugPrint('[Kuwo] nmobi resolve error: $e');
    }
    try {
      final uri = Uri.parse(
          'http://antiserver.kuwo.cn/anti.s?type=convert_url&rid=MUSIC_$cleanRid&format=mp3&response=url');
      final res = await _http.get(uri, headers: {
        'User-Agent': 'Mozilla/5.0'
      }).timeout(const Duration(seconds: 4));
      final text = utf8.decode(res.bodyBytes).trim();
      if (text.startsWith('http')) return text;
    } catch (e) {
      debugPrint('[Kuwo] anti resolve error: $e');
    }
    return null;
  }

  Future<String?> _tryKuwoDirect(
      String title, String artist, int durationSec, SoundQuality quality) async {
    try {
      final kw = Uri.encodeComponent('$title $artist'.trim());
      final uri = Uri.parse(
          'http://search.kuwo.cn/r.s?client=kt&all=$kw&pn=0&rn=12&ft=music&encoding=utf8&rformat=json');
      final res = await _http.get(uri, headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
      }).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) {
        debugPrint('[Kuwo] search HTTP ${res.statusCode}');
        return null;
      }
      final fixed = utf8
          .decode(res.bodyBytes)
          .replaceAll("'", '"')
          .replaceAll('&nbsp;', ' ')
          .replaceAll('&apos;', "'");
      final json = jsonDecode(fixed);
      final abslist = (json['abslist'] ?? []) as List<dynamic>;
      debugPrint('[Kuwo] search returned ${abslist.length} candidates');
      for (final item in abslist) {
        final candTitle = item['SONGNAME'] as String? ?? '';
        final candArtist = item['ARTIST'] as String? ?? '';
        final candDur =
            int.tryParse(item['DURATION']?.toString() ?? '') ?? 0;
        if (!_isKuwoMatch(candTitle, candArtist, candDur, title, artist, durationSec)) {
          continue;
        }
        final rid = item['MUSICRID'] as String? ?? '';
        debugPrint('[Kuwo] match: $candTitle / $candArtist ${candDur}s rid=$rid');
        if (rid.isNotEmpty) {
          final url = await _resolveKuwoRid(rid, quality);
          if (url != null) return url;
        }
      }
      debugPrint('[Kuwo] no matching candidate');
    } catch (e) {
      debugPrint('[Kuwo] direct error: $e');
    }
    return null;
  }

  Future<String?> _tryOiapiDirect(
      String title, String artist, int durationSec, SoundQuality quality) async {
    final br = switch (quality) {
      SoundQuality.lossless || SoundQuality.hires => '1',
      SoundQuality.standard => '7',
      SoundQuality.exhigh => '5',
    };
    final kw = Uri.encodeComponent('$title $artist'.trim());
    // oiapi at flac bitrate can return no data for a song that exists
    // at 320/128 (Hong Kong br=1 empty, br=5 full), fall through.
    for (final tryBr in <String>{br, '5', '7'}) {
    for (var n = 1; n <= 3; n++) {
      try {
        final uri = Uri.parse('https://oiapi.net/api/Kuwo?msg=$kw&n=$n&br=$tryBr'); 
        final res = await _http.get(uri, headers: {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
        }).timeout(const Duration(seconds: 5));
        if (res.statusCode != 200) continue;
        final json = jsonDecode(utf8.decode(res.bodyBytes));
        final data = json['data'];
        if (data == null) continue;
        final candTitle = data['song'] as String? ?? '';
        final candArtist = data['singer'] as String? ?? '';
        final candDur = int.tryParse(data['time']?.toString() ?? '') ?? 0;
        if (!_isKuwoMatch(candTitle, candArtist, candDur, title, artist, durationSec)) {
          continue;
        }
        debugPrint('[Oiapi] match br=$tryBr n=$n: $candTitle / $candArtist ${candDur}s');
        // Direct url first: re-resolving rid via Kuwo can return a
        // 5s trial snippet while oiapi direct is full (Hong Kong
        // direct 217s, resolved probed=5s).
        final direct = data['url'] as String?;
        if (direct != null && direct.startsWith('http')) return direct;
        final rid = data['id']?.toString() ?? data['rid']?.toString() ?? '';
        if (rid.isNotEmpty) {
          final resolved = await _resolveKuwoRid(rid, quality);
          if (resolved != null) return resolved;
        }
      } catch (e) {
        debugPrint('[Oiapi] error br=$tryBr n=$n: $e');
      }
    }
    }
    return null;
  } 

  Future<String?> getSongUrl(
    int id, {
    String level = 'exhigh',
    String? name,
    String? artist,
    int? duration,
  }) async {
    final q = SoundQuality.values.firstWhere(
      (item) => item.code == level,
      orElse: () => SoundQuality.exhigh,
    );
    final (url, _) = await getSongUrlWithSpec(
      id,
      quality: q,
      name: name,
      artist: artist,
      duration: duration,
    );
    return url;
  }

  Future<List<LyricLine>> getLyric(int id) {
    return cache.getOrFetch(
      'lyric_$id',
      () async {
        try {
          final json = await _get('/lyric', {'id': id});
          final yrc = json['yrc']?['lyric'] as String?;
          final lrc = json['lrc']?['lyric'] as String?;
          final tlyric = json['tlyric']?['lyric'] as String?;
          return LyricsParser.parse(yrc: yrc, lrc: lrc, translation: tlyric);
        } catch (e) {
          debugPrint('getLyric error: $e');
          return const <LyricLine>[];
        }
      },
      ttl: const Duration(minutes: 10),
    );
  }

  // --- Search ---

  Future<Map<String, dynamic>> search(
    String keywords, {
    int type = 1,
    int limit = 30,
    int offset = 0,
  }) async {
    try {
      final json = await _get('/search', {
        'keywords': keywords,
        'stype': type,
        'limit': limit,
        'offset': offset,
      });
      return json['result'] as Map<String, dynamic>? ?? {};
    } catch (e) {
      debugPrint('search error: $e');
      return {};
    }
  }

  Future<List<String>> getHotSearch() {
    return cache.getOrFetch(
      'hot_search',
      () async {
        try {
          final json = await _get('/search/hot');
          final data =
              (json['data'] ?? json['result']?['hots'] ?? []) as List<dynamic>;
          final list = data
              .map((d) => (d['searchWord'] ?? d['first'] ?? '') as String)
              .where((s) => s.isNotEmpty)
              .toList();
          if (list.isNotEmpty) return list;
        } catch (e) {
          debugPrint('getHotSearch error: $e');
        }
        return const ['周杰伦', '林俊杰', '陈奕迅', 'Taylor Swift', '王菲', '陶喆'];
      },
      ttl: const Duration(minutes: 10),
    );
  }

  // --- Artist & Radio ---

  Future<Map<String, dynamic>> getArtistDetail(int id) {
    return cache.getOrFetch('artist_detail_$id', () async {
      final json = await _get('/artist/detail', {'id': id});
      return json as Map<String, dynamic>;
    });
  }

  Future<List<Album>> getArtistAlbums(int id, {int limit = 30}) {
    return cache.getOrFetch('artist_albums_${id}_$limit', () async {
      final json = await _get('/artist/album', {'id': id, 'limit': limit});
      final list = (json['hotAlbums'] ?? []) as List<dynamic>;
      return list
          .map((a) => Album.fromJson(a as Map<String, dynamic>))
          .toList();
    });
  }

  Future<List<BannerItem>> getDjBanners() {
    return cache.getOrFetch('dj_banners', () async {
      try {
        final json = await _get('/dj/banner');
        final list = (json['data'] ?? []) as List<dynamic>;
        return list
            .map((b) => BannerItem.fromJson(b as Map<String, dynamic>))
            .toList();
      } catch (_) {
        return const <BannerItem>[];
      }
    });
  }

  Future<List<Playlist>> getDjRecommend() {
    return cache.getOrFetch('dj_recommend', () async {
      try {
        final json = await _get('/dj/recommend');
        final list = (json['djRadios'] ?? []) as List<dynamic>;
        return list.map((d) {
          return Playlist(
            id: (d['id'] as num?)?.toInt() ?? 0,
            name: d['name'] as String? ?? S.radioStation,
            coverImgUrl: (d['picUrl'] ?? '') as String,
            description: d['rcmdtext'] as String?,
            playCount: (d['playCount'] as num?)?.toInt(),
            trackCount: (d['programCount'] as num?)?.toInt(),
          );
        }).toList();
      } catch (_) {
        return const <Playlist>[];
      }
    });
  }

  // --- Auth ---

  Future<String> getQrKey() async {
    final json = await _get('/login/qr/key', {
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
    // Same fallbacks as the native Swift client: data.unikey, then a
    // flat unikey. An empty key must throw instead of silently
    // producing a QR dialog that spins forever.
    final key =
        (json['data']?['unikey'] ?? json['unikey'] ?? '').toString();
    debugPrint('[QrLogin] getQrKey ok=${key.isNotEmpty}'); 
    if (key.isEmpty) {
      debugPrint('[QrLogin] getQrKey returned no unikey: $json');
      throw Exception('QR key missing in response');
    }
    return key;
  }

  /// Returns either a `data:image/...` QR image or the QR content URL
  /// to render locally. The core's qrimg can come back empty (seen
  /// 2026-12-18: status flipped to "scan" with a forever spinner), so
  /// fall back to the standard login URL built from the unikey, the
  /// same content the native client encodes from qrurl.
  Future<String> createQrUrl(String key) async {
    final fallback = 'https://music.163.com/login?codekey=$key';
    try {
      final json = await _get('/login/qr/create', {
        'key': key,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      final data = (json['data'] as Map<String, dynamic>?) ?? json;
      final qrimg = (data['qrimg'] ?? '') as String;
      if (qrimg.isNotEmpty) return qrimg;
      final qrurl = (data['qrurl'] ?? '') as String;
      if (qrurl.isNotEmpty) return qrurl;
      debugPrint('[QrLogin] create returned no qrimg/qrurl: $json');
    } catch (e) {
      debugPrint('[QrLogin] create failed, using local QR: $e');
    }
    return fallback;
  }

  Future<Map<String, dynamic>> checkQrStatus(String key) async {
    final json = await _get('/login/qr/check', {
      'key': key,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
    return json as Map<String, dynamic>;
  }

  Future<UserProfile?> getLoginStatus() async {
    try {
      final json = await _get('/login/status');
      final profile = json['data']?['profile'] ?? json['profile'];
      if (profile != null) {
        return UserProfile.fromJson(profile as Map<String, dynamic>);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> logout() async {
    try {
      await _post('/logout');
      invalidateUserCaches();
    } catch (_) {}
  }

  // --- User Library ---

  Future<List<Playlist>> getUserPlaylists(
    int uid, {
    int limit = 50,
    int offset = 0,
  }) {
    return cache.getOrFetch('user_playlists_${uid}_${limit}_$offset', () async {
      try {
        final json = await _get('/user/playlist', {
          'uid': uid,
          'limit': limit,
          'offset': offset,
        });
        final list = (json['playlist'] ?? []) as List<dynamic>;
        return list
            .map((p) => Playlist.fromJson(p as Map<String, dynamic>))
            .toList();
      } catch (e) {
        debugPrint('getUserPlaylists error: $e');
        return const <Playlist>[];
      }
    });
  }

  Future<bool> likeSong(int id, {bool like = true}) async {
    try {
      final json = await _post('/like', queryParams: {'id': id, 'like': like});
      return json['code'] == 200;
    } catch (e) {
      debugPrint('likeSong error: $e');
      return false;
    }
  }

  Future<List<int>> getLikeList(int uid) {
    return cache.getOrFetch('likelist_$uid', () async {
      try {
        final json = await _get('/likelist', {'uid': uid});
        final ids = (json['ids'] ?? []) as List<dynamic>;
        return ids.map((id) => (id as num).toInt()).toList();
      } catch (_) {
        return const <int>[];
      }
    });
  }

  // --- Local Persistence ---

  Future<List<Song>> getHistory() async {
    try {
      final json = await _get('/history');
      final list = (json['songs'] ?? []) as List<dynamic>;
      return list
          .map((s) => Song.fromJson(s as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<Song> songs) async {
    try {
      await _post(
        '/history',
        body: {'songs': songs.map((s) => s.toJson()).toList()},
      );
    } catch (_) {}
  }

  Future<List<Song>> getFavorites() async {
    try {
      final json = await _get('/favorites');
      final list = (json['songs'] ?? []) as List<dynamic>;
      return list
          .map((s) => Song.fromJson(s as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveFavorites(List<Song> songs) async {
    try {
      await _post(
        '/favorites',
        body: {'songs': songs.map((s) => s.toJson()).toList()},
      );
    } catch (_) {}
  }
}
