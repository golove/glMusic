import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:glmusic/providers/source_settings_provider.dart';
import 'package:glmusic/services/rust_core_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Mac-synced SourceSettingsProvider & URL helpers', () {
    test('defaults order QLM -> GD -> Kuwo -> oiapi and custom source inserts first', () async {
      final settings = SourceSettingsProvider();
      await settings.ready;
      settings.restoreDefaults();

      expect(settings.autoUnblock, isTrue);
      expect(
        settings.sources.map((s) => s.id).toList(),
        ['qlm', 'gd', 'kuwo', 'oiapi'],
      );

      final custom = MusicSource(
        id: 'svc-test',
        name: '自建源',
        kind: 'service',
        url: 'https://example.com/api.php',
      );
      settings.addSource(custom);
      expect(settings.sources.first.id, 'svc-test');

      settings.remove(custom);
      expect(settings.sources.first.id, 'qlm');
    });

    test('validates playable remote URLs and upgrades only NetEase CDN to HTTPS', () {
      expect(RustCoreService.isPlayableRemoteUrl('https://api.qlm.org.cn/a.mp3'), isTrue);
      expect(RustCoreService.isPlayableRemoteUrl('http://cdn.example.com/a.flac'), isTrue);
      expect(RustCoreService.isPlayableRemoteUrl(''), isFalse);
      expect(RustCoreService.isPlayableRemoteUrl('file:///tmp/a.mp3'), isFalse);

      expect(
        RustCoreService.normalizeAudioUrl('http://m701.music.126.net/song.mp3'),
        'https://m701.music.126.net/song.mp3',
      );
      expect(
        RustCoreService.normalizeAudioUrl('http://cdn.example.com/song.mp3'),
        'http://cdn.example.com/song.mp3',
      );
    });
  });
}
