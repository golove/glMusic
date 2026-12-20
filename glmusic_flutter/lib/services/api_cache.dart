import 'dart:collection';

class _CacheEntry<T> {
  final T value;
  final DateTime expiresAt;

  _CacheEntry(this.value, this.expiresAt);

  bool isFresh(DateTime now) => now.isBefore(expiresAt);
}

/// Thread-safe (single-isolate) LRU + TTL memory cache with single-flight request deduplication.
class ApiCache {
  final int maxEntries;
  final LinkedHashMap<String, _CacheEntry<dynamic>> _entries =
      LinkedHashMap<String, _CacheEntry<dynamic>>();
  final Map<String, Future<dynamic>> _inFlight = {};

  ApiCache({this.maxEntries = 200});

  /// Returns fresh cached value synchronously, or `null` if missing/expired.
  T? getSync<T>(String key) {
    final entry = _entries[key];
    if (entry == null) return null;
    if (!entry.isFresh(DateTime.now())) {
      _entries.remove(key);
      return null;
    }
    // Touch LRU order
    _entries.remove(key);
    _entries[key] = entry;
    return entry.value as T;
  }

  /// Stores [value] directly with [ttl].
  void set<T>(String key, T value, {Duration ttl = const Duration(minutes: 5)}) {
    _entries.remove(key);
    _entries[key] = _CacheEntry<T>(value, DateTime.now().add(ttl));
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  /// Fetches via [fetcher] with TTL caching and single-flight deduplication.
  /// Errors are never cached and clear the in-flight entry immediately.
  Future<T> getOrFetch<T>(
    String key,
    Future<T> Function() fetcher, {
    Duration ttl = const Duration(minutes: 5),
  }) {
    final cached = getSync<T>(key);
    if (cached != null) {
      return Future<T>.value(cached);
    }

    final existing = _inFlight[key];
    if (existing != null) {
      return existing.then((v) => v as T);
    }

    final future = fetcher().then((result) {
      set<T>(key, result, ttl: ttl);
      _inFlight.remove(key);
      return result;
    }).catchError((Object err, StackTrace st) {
      _inFlight.remove(key);
      Error.throwWithStackTrace(err, st);
    });

    _inFlight[key] = future;
    return future;
  }

  void invalidate(String key) {
    _entries.remove(key);
  }

  void invalidatePrefix(String prefix) {
    final keysToRemove =
        _entries.keys.where((k) => k.startsWith(prefix)).toList(growable: false);
    for (final k in keysToRemove) {
      _entries.remove(k);
    }
  }

  void clear() {
    _entries.clear();
    _inFlight.clear();
  }

  int get length => _entries.length;
}
