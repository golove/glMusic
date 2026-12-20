import 'package:flutter_test/flutter_test.dart';
import 'package:glmusic/services/api_cache.dart';

void main() {
  group('ApiCache', () {
    test('caches hits within TTL and deduplicates concurrent in-flight fetches', () async {
      final cache = ApiCache(maxEntries: 4);
      int fetchCount = 0;

      Future<String> slowFetch() async {
        fetchCount++;
        await Future.delayed(const Duration(milliseconds: 20));
        return 'payload';
      }

      final results = await Future.wait([
        cache.getOrFetch('k1', slowFetch),
        cache.getOrFetch('k1', slowFetch),
        cache.getOrFetch('k1', slowFetch),
      ]);

      expect(results, ['payload', 'payload', 'payload']);
      expect(fetchCount, 1);
      expect(cache.getSync<String>('k1'), 'payload');
    });

    test('does not cache failed futures and supports prefix invalidation & LRU cap', () async {
      final cache = ApiCache(maxEntries: 2);

      await expectLater(
        cache.getOrFetch<String>('err', () async => throw Exception('boom')),
        throwsException,
      );
      expect(cache.getSync<String>('err'), isNull);

      cache.set('user_1', 'a');
      cache.set('user_2', 'b');
      expect(cache.length, 2);

      cache.set('other', 'c');
      expect(cache.length, 2);
      expect(cache.getSync<String>('user_1'), isNull);

      cache.invalidatePrefix('user_');
      expect(cache.getSync<String>('user_2'), isNull);
      expect(cache.getSync<String>('other'), 'c');
    });
  });
}
