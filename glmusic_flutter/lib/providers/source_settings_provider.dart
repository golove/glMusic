import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One entry in the unblock-source priority queue.
class MusicSource {
  final String id;
  final String name;

  /// builtin | service | js
  final String kind;
  final String url;
  bool enabled;

  MusicSource({
    required this.id,
    required this.name,
    required this.kind,
    required this.url,
    this.enabled = true,
  });

  bool get isBuiltin => kind == 'builtin';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'url': url,
        'enabled': enabled,
      };

  factory MusicSource.fromJson(Map<String, dynamic> json) => MusicSource(
        id: json['id'] as String,
        name: json['name'] as String,
        kind: json['kind'] as String,
        url: json['url'] as String,
        enabled: json['enabled'] as bool? ?? true,
      );
}

/// 音源与试听设置: auto-unblock toggle + ordered source queue.
/// Singleton so RustCoreService can read it without a BuildContext.
class SourceSettingsProvider extends ChangeNotifier {
  static final SourceSettingsProvider _instance =
      SourceSettingsProvider._internal();
  factory SourceSettingsProvider() => _instance;
  SourceSettingsProvider._internal() {
    _loadFuture = _load();
  }

  static const _autoKey = 'glmusic_source_auto_unblock';
  static const _listKey = 'glmusic_source_queue';
  static const builtInQlmId = 'qlm';

  late final Future<void> _loadFuture;
  Future<void> get ready => _loadFuture;

  bool _autoUnblock = true;
  bool get autoUnblock => _autoUnblock;

  List<MusicSource> _sources = _defaults();
  List<MusicSource> get sources => List.unmodifiable(_sources);

  static MusicSource builtInQlm() => MusicSource(
        id: builtInQlmId,
        name: '七零喵',
        kind: 'builtin',
        url: 'https://api.qlm.org.cn',
      );

  static List<MusicSource> _defaults() => [
        builtInQlm(),
        MusicSource(
          id: 'gd',
          name: 'GD 音乐台',
          kind: 'builtin',
          url: 'https://music-api.gdstudio.xyz/api.php',
        ),
        MusicSource(
          id: 'kuwo',
          name: '酷我直连',
          kind: 'builtin',
          url: 'https://www.kuwo.cn',
        ),
        MusicSource(
          id: 'oiapi',
          name: 'oiapi 酷我',
          kind: 'builtin',
          url: 'https://oiapi.net/api/Kuwo',
        ),
      ];

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _autoUnblock = prefs.getBool(_autoKey) ?? true;
    final raw = prefs.getString(_listKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = (jsonDecode(raw) as List)
            .map((e) => MusicSource.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) {
          // 内置七零喵源不在已保存配置里时自动补到内置源最前（与 Mac 版 loadConfigsSync 同步）
          if (!list.any((s) => s.id == builtInQlmId)) {
            final firstBuiltinIdx = list.indexWhere((s) => s.isBuiltin);
            list.insert(firstBuiltinIdx >= 0 ? firstBuiltinIdx : 0, builtInQlm());
            _sources = list;
            await _save();
          } else {
            _sources = list;
          }
        }
      } catch (_) {
        _sources = _defaults();
      }
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoKey, _autoUnblock);
    await prefs.setString(
        _listKey, jsonEncode(_sources.map((s) => s.toJson()).toList()));
  }

  void setAutoUnblock(bool value) {
    _autoUnblock = value;
    notifyListeners();
    _save();
  }

  void setEnabled(MusicSource source, bool value) {
    source.enabled = value;
    notifyListeners();
    _save();
  }

  void move(MusicSource source, int delta) {
    final i = _sources.indexOf(source);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= _sources.length) return;
    _sources.removeAt(i);
    _sources.insert(j, source);
    notifyListeners();
    _save();
  }

  void remove(MusicSource source) {
    if (source.isBuiltin) return;
    _sources.remove(source);
    notifyListeners();
    _save();
  }

  void addSource(MusicSource source) {
    // 用户新增自定义源排在最前，与 Mac 版保持一致
    _sources.insert(0, source);
    notifyListeners();
    _save();
  }

  void restoreDefaults() {
    _autoUnblock = true;
    _sources = _defaults();
    notifyListeners();
    _save();
  }
}
