import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/music.dart';
import '../services/audio_service.dart';
import '../services/rust_core_service.dart';

/// One downloaded song on disk: audio file + cover + metadata,
/// persisted in an index.json next to the files so the download
/// page (and offline playback) survives restarts with covers.
class DownloadedSong {
  final Song song;
  final String fileName;
  final String? coverFileName;
  final int sizeBytes;
  final int downloadedAtMs;

  const DownloadedSong({
    required this.song,
    required this.fileName,
    this.coverFileName,
    required this.sizeBytes,
    required this.downloadedAtMs,
  });

  Map<String, dynamic> toJson() => {
        'song': song.toJson(),
        'fileName': fileName,
        'coverFileName': coverFileName,
        'sizeBytes': sizeBytes,
        'downloadedAtMs': downloadedAtMs,
      };

  factory DownloadedSong.fromJson(Map<String, dynamic> json) {
    return DownloadedSong(
      song: Song.fromJson((json['song'] ?? {}) as Map<String, dynamic>),
      fileName: json['fileName'] as String? ?? '',
      coverFileName: json['coverFileName'] as String?,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      downloadedAtMs: (json['downloadedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Downloads, local library index and offline playback lookup.
///
/// Singleton (like RustCoreService) so PlayerProvider can ask for a
/// local file without a BuildContext; registered in MultiProvider
/// for the UI to watch.
class DownloadProvider extends ChangeNotifier {
  static final DownloadProvider _instance = DownloadProvider._internal();
  factory DownloadProvider() => _instance;
  DownloadProvider._internal() {
    _ready = _load();
  }

  final RustCoreService _core = RustCoreService();
  final AudioService _audio = AudioService();

  Directory? _dir;
  late final Future<void> _ready;
  List<DownloadedSong> _entries = [];
  final Map<int, double> _progress = {};
  final Map<int, Song> _downloading = {};

  List<DownloadedSong> get entries => List.unmodifiable(_entries);
  List<Song> get songs => _entries.map((e) => e.song).toList();
  int get count => _entries.length;
  int get totalBytes => _entries.fold(0, (sum, e) => sum + e.sizeBytes);
  List<Song> get downloadingSongs => _downloading.values.toList();

  bool isDownloaded(int songId) => _entries.any((e) => e.song.id == songId);
  bool isDownloading(int songId) => _downloading.containsKey(songId);
  double? progressFor(int songId) => _progress[songId];

  DownloadedSong? entryFor(int songId) {
    for (final e in _entries) {
      if (e.song.id == songId) return e;
    }
    return null;
  }

  String? coverPathFor(DownloadedSong entry) {
    final dir = _dir;
    final cover = entry.coverFileName;
    if (dir == null || cover == null || cover.isEmpty) return null;
    final path = '${dir.path}/$cover';
    return File(path).existsSync() ? path : null;
  }

  /// Absolute path of the downloaded audio file, or null when the
  /// song is not downloaded (or its file vanished). PlayerProvider
  /// checks this before resolving any network URL, so downloaded
  /// songs play offline and never hit a trial snippet.
  Future<String?> localFilePath(int songId) async {
    await _ready;
    final dir = _dir;
    final entry = entryFor(songId);
    if (dir == null || entry == null) return null;
    final path = '${dir.path}/${entry.fileName}';
    return File(path).existsSync() ? path : null;
  }

  Future<Directory> _ensureDir() async {
    final cached = _dir;
    if (cached != null) return cached;
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}/downloads');
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    _dir = dir;
    return dir;
  }

  Future<void> _load() async {
    try {
      final dir = await _ensureDir();
      // Clean up interrupted partial downloads from a previous run.
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.endsWith('.part')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
      final indexFile = File('${dir.path}/index.json');
      if (indexFile.existsSync()) {
        final decoded = jsonDecode(await indexFile.readAsString());
        if (decoded is List) {
          _entries = decoded
              .whereType<Map<String, dynamic>>()
              .map(DownloadedSong.fromJson)
              .where((e) =>
                  e.fileName.isNotEmpty &&
                  File('${dir.path}/${e.fileName}').existsSync())
              .toList()
            ..sort((a, b) => b.downloadedAtMs.compareTo(a.downloadedAtMs));
        }
      }
    } catch (e) {
      debugPrint('[Downloads] load failed: $e');
    }
    notifyListeners();
  }

  Future<void> _saveIndex() async {
    final dir = await _ensureDir();
    final tmp = File('${dir.path}/index.json.tmp');
    await tmp.writeAsString(
      jsonEncode(_entries.map((e) => e.toJson()).toList()),
    );
    await tmp.rename('${dir.path}/index.json');
  }

  /// Download a song at the given quality. Iterates the same URL
  /// candidates as playback, skipping trial-flagged and
  /// snippet-probed sources, so what lands on disk is the full
  /// track. Returns true when the song is downloaded afterwards.
  Future<bool> download(
    Song song, {
    SoundQuality quality = SoundQuality.exhigh,
  }) async {
    debugPrint('[Downloads] start ${song.name} id=${song.id}');
    await _ready;
    debugPrint('[Downloads] ready, entries=${_entries.length}');
    if (isDownloaded(song.id)) return true;
    if (isDownloading(song.id)) return false;
    _downloading[song.id] = song;
    _progress[song.id] = 0;
    notifyListeners();
    try {
      final seen = <String>{};
      await for (final candidate in _core.songUrlCandidates(
        song.id,
        quality: quality,
        name: song.name,
        artist: song.artistText,
        duration: song.duration ~/ 1000,
      )) {
        debugPrint('[Downloads] candidate ${candidate.$4} trial=${candidate.$3}');
        final url = candidate.$1;
        if (!seen.add(url)) continue;
        if (candidate.$3) {
          debugPrint('[Downloads] ${candidate.$4} trial-flagged, skipping');
          continue;
        }
        if (song.duration > 90000) {
          final probed = await _audio.probeDuration(url);
          if (probed != null &&
              probed.inMilliseconds > 0 &&
              probed.inMilliseconds < song.duration * 0.5) {
            debugPrint(
                '[Downloads] ${candidate.$4} snippet ${probed.inSeconds}s, skipping');
            continue;
          }
        }
        try {
          await _downloadFromUrl(song, url);
          debugPrint('[Downloads] ${song.name} done via ${candidate.$4}');
          return true;
        } catch (e) {
          debugPrint('[Downloads] ${candidate.$4} failed: $e');
          _progress[song.id] = 0;
          notifyListeners();
          continue;
        }
      }
      return false;
    } finally {
      _downloading.remove(song.id);
      _progress.remove(song.id);
      notifyListeners();
    }
  }

  Future<void> _downloadFromUrl(Song song, String rawUrl) async {
    final dir = await _ensureDir();
    final url = AudioService.normalizeUrl(rawUrl);
    final client = http.Client();
    final partFile = File('${dir.path}/${song.id}.part');
    try {
      final request = http.Request('GET', Uri.parse(url));
      request.headers['User-Agent'] =
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
          'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';
      final response =
          await client.send(request).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final total = response.contentLength ?? 0;
      var received = 0;
      var lastNotified = 0;
      final sink = partFile.openWrite();
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0 && received - lastNotified > 256 * 1024) {
            lastNotified = received;
            _progress[song.id] = (received / total).clamp(0.0, 1.0);
            notifyListeners();
          }
        }
      } finally {
        await sink.close();
      }
      final size = await partFile.length();
      if (size < 50 * 1024) {
        throw const HttpException('downloaded file too small');
      }
      final ext = _extensionFor(url, response.headers['content-type']);
      final fileName = '${song.id}.$ext';
      final target = File('${dir.path}/$fileName');
      if (target.existsSync()) await target.delete();
      await partFile.rename(target.path);

      final coverFileName = await _downloadCover(song, dir);
      _entries.removeWhere((e) => e.song.id == song.id);
      _entries.insert(
        0,
        DownloadedSong(
          song: song,
          fileName: fileName,
          coverFileName: coverFileName,
          sizeBytes: size,
          downloadedAtMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      await _saveIndex();
      notifyListeners();
    } catch (_) {
      try {
        if (partFile.existsSync()) await partFile.delete();
      } catch (_) {}
      rethrow;
    } finally {
      client.close();
    }
  }

  String _extensionFor(String url, String? contentType) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    for (final ext in ['flac', 'mp3', 'm4a', 'aac', 'ogg', 'wav']) {
      if (path.endsWith('.$ext')) return ext;
    }
    final type = (contentType ?? '').toLowerCase();
    if (type.contains('flac')) return 'flac';
    if (type.contains('mp4') || type.contains('m4a')) return 'm4a';
    if (type.contains('ogg')) return 'ogg';
    return 'mp3';
  }

  /// Save the cover next to the audio so the download page keeps
  /// its artwork offline (the rust version lost covers by only
  /// saving audio). Best-effort: a missing cover never fails the
  /// download itself.
  Future<String?> _downloadCover(Song song, Directory dir) async {
    final picUrl = song.album.picUrl;
    if (picUrl.isEmpty) return null;
    try {
      final response = await http
          .get(Uri.parse(AudioService.normalizeUrl(picUrl)))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        return null;
      }
      final coverFileName = '${song.id}.jpg';
      await File('${dir.path}/$coverFileName')
          .writeAsBytes(response.bodyBytes);
      return coverFileName;
    } catch (_) {
      return null;
    }
  }

  /// Sequentially download every not-yet-downloaded song.
  /// Returns how many succeeded (already-downloaded count as done).
  Future<int> downloadAll(
    List<Song> songs, {
    SoundQuality quality = SoundQuality.exhigh,
  }) async {
    var ok = 0;
    for (final song in songs) {
      if (isDownloaded(song.id)) {
        ok++;
        continue;
      }
      if (await download(song, quality: quality)) ok++;
    }
    return ok;
  }

  Future<void> delete(int songId) async {
    await _ready;
    final entry = entryFor(songId);
    if (entry == null) return;
    _entries.removeWhere((e) => e.song.id == songId);
    await _saveIndex();
    notifyListeners();
    final dir = _dir;
    if (dir == null) return;
    for (final name in [entry.fileName, entry.coverFileName]) {
      if (name == null || name.isEmpty) continue;
      try {
        final file = File('${dir.path}/$name');
        if (file.existsSync()) await file.delete();
      } catch (_) {}
    }
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}
