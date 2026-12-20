import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/music.dart';
import '../l10n/app_strings.dart';

/// Local custom playlists manager persisted in SharedPreferences.
class CustomPlaylistProvider extends ChangeNotifier {
  static const String _storageKey = 'glmusic_custom_playlists_v1';

  List<CustomPlaylist> _playlists = [];
  bool _loaded = false;

  List<CustomPlaylist> get playlists => List.unmodifiable(_playlists);
  bool get isLoaded => _loaded;

  CustomPlaylistProvider() {
    load();
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        _playlists = list
            .map((e) => CustomPlaylist.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      _loaded = true;
      notifyListeners();
    } catch (_) {
      _loaded = true;
    }
  }

  CustomPlaylist? byId(String id) {
    for (final p in _playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  CustomPlaylist createPlaylist(String name, {String description = ''}) {
    final trimmed = name.trim();
    final now = DateTime.now().millisecondsSinceEpoch;
    final playlist = CustomPlaylist(
      id: 'cp_${now}_${_playlists.length}',
      name: trimmed.isEmpty ? S.newPlaylist : trimmed,
      description: description.trim(),
      songs: const [],
      createdAtMs: now,
    );
    _playlists = [playlist, ..._playlists];
    notifyListeners();
    _persist();
    return playlist;
  }

  void deletePlaylist(String id) {
    final next = _playlists.where((p) => p.id != id).toList();
    if (next.length == _playlists.length) return;
    _playlists = next;
    notifyListeners();
    _persist();
  }

  void renamePlaylist(String id, String name, {String? description}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _playlists = _playlists.map((p) {
      if (p.id != id) return p;
      return p.copyWith(
        name: trimmed,
        description: description?.trim(),
      );
    }).toList();
    notifyListeners();
    _persist();
  }

  bool addSong(String playlistId, Song song) {
    bool added = false;
    _playlists = _playlists.map((p) {
      if (p.id != playlistId) return p;
      if (p.songs.any((s) => s.id == song.id)) return p;
      added = true;
      return p.copyWith(songs: [song, ...p.songs]);
    }).toList();
    if (added) {
      notifyListeners();
      _persist();
    }
    return added;
  }

  void removeSong(String playlistId, int songId) {
    bool changed = false;
    _playlists = _playlists.map((p) {
      if (p.id != playlistId) return p;
      final filtered = p.songs.where((s) => s.id != songId).toList();
      if (filtered.length == p.songs.length) return p;
      changed = true;
      return p.copyWith(songs: filtered);
    }).toList();
    if (changed) {
      notifyListeners();
      _persist();
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_playlists.map((p) => p.toJson()).toList());
      await prefs.setString(_storageKey, encoded);
    } catch (_) {}
  }
}
