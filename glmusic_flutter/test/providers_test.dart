import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:glmusic/models/music.dart';
import 'package:glmusic/providers/custom_playlist_provider.dart';
import 'package:glmusic/providers/sleep_timer_provider.dart';
import 'package:glmusic/providers/player_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AudioQualitySpec', () {
    test('parses Hi-Res, Lossless, and 30s Trial specs accurately', () {
      final hires = AudioQualitySpec.fromUrlData(
        {
          'url': 'https://cdn.example.com/track.flac',
          'level': 'hires',
          'type': 'flac',
          'br': 1850000,
          'sr': 96000,
          'size': 42 * 1024 * 1024,
        },
        SoundQuality.hires,
      );
      expect(hires.isHiRes, isTrue);
      expect(hires.isLossless, isTrue);
      expect(hires.formattedSampleRate, '96 kHz');
      expect(hires.formattedBitDepth, '24-bit');

      final trial = AudioQualitySpec.fromUrlData(
        {
          'url': 'https://cdn.example.com/trial.mp3',
          'level': 'standard',
          'freeTrialInfo': {'start': 0, 'end': 30},
        },
        SoundQuality.exhigh,
      );
      expect(trial.isTrial, isTrue);
      expect(trial.isHiRes, isFalse);
      expect(trial.isLossless, isFalse);
    });
  });

  group('CustomPlaylistProvider', () {
    test('creates, adds unique songs, renames, removes song, and deletes playlist', () async {
      final provider = CustomPlaylistProvider();
      await provider.load();

      final created = provider.createPlaylist('深夜电台', description: 'Lo-Fi');
      expect(provider.playlists.length, 1);

      const song = Song(
        id: 101,
        name: 'Night Drive',
        artists: [Artist(id: 1, name: 'Artist A')],
        artistText: 'Artist A',
        album: Album(id: 10, name: 'Album X', picUrl: 'https://img/a.jpg'),
        duration: 210000,
        durationText: '3:30',
      );

      expect(provider.addSong(created.id, song), isTrue);
      expect(provider.addSong(created.id, song), isFalse); // no duplicates
      expect(provider.byId(created.id)?.songs.length, 1);
      expect(provider.byId(created.id)?.coverUrl, 'https://img/a.jpg');

      provider.renamePlaylist(created.id, '晨间清醒');
      expect(provider.byId(created.id)?.name, '晨间清醒');

      provider.removeSong(created.id, 101);
      expect(provider.byId(created.id)?.songs, isEmpty);

      provider.deletePlaylist(created.id);
      expect(provider.playlists, isEmpty);
    });
  });

  group('SleepTimerProvider', () {
    test('formats minute presets and end-of-song badge properly', () {
      final timer = SleepTimerProvider();
      final player = PlayerProvider();
      addTearDown(() {
        timer.dispose();
        player.dispose();
      });

      timer.startMinutes(30, player);
      expect(timer.isActive, isTrue);
      expect(timer.shortBadgeText, '30m');
      expect(timer.remainingFormatted, '30:00');

      timer.startEndOfSong(player);
      expect(timer.kind, SleepTimerKind.endOfSong);
      expect(timer.shortBadgeText, '本曲');

      timer.cancel();
      expect(timer.isActive, isFalse);
    });
  });
}
