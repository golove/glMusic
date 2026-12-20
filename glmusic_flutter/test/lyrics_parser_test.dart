import 'package:flutter_test/flutter_test.dart';
import 'package:glmusic/services/lyrics_parser.dart';

void main() {
  group('LyricsParser YRC', () {
    test('parses word-by-word timestamps, trims boundary blanks, and aligns translation', () {
      const yrc = '''
[1000,3000](1000,500,0)Hello (1600,1000,0)World (2600,400,0) 
[5000,2000](5000,1000,0)Second(6000,1000,0)Line
''';
      const trans = '''
[00:01.05]你好世界
[00:05.10]第二行
''';

      final lines = LyricsParser.parse(yrc: yrc, translation: trans);
      expect(lines.length, 2);

      final first = lines[0];
      expect(first.isWordSynced, isTrue);
      expect(first.text, 'Hello World');
      expect(first.translation, '你好世界');
      expect(first.words.length, 2);
      expect(first.progressAt(0.5), 0.0);
      // Mid first word (1.25s => 50% of 6 chars out of 12 total chars = 0.25)
      expect(first.progressAt(1.25), closeTo(0.25, 0.02));
      // During inter-word pause (1.55s => first word completed: 6/12 = 0.5)
      expect(first.progressAt(1.55), closeTo(0.5, 0.02));
      // Completed
      expect(first.progressAt(3.0), 1.0);
    });
  });

  group('LyricsParser LRC & binary search', () {
    test('supports multi-timestamp lines and [offset:] tag', () {
      const lrc = '''
[offset:500]
[00:10.00][00:30.00]Chorus line
[00:20.00]Verse line
''';
      final lines = LyricsParser.parse(lrc: lrc);
      expect(lines.length, 3);
      expect(lines[0].time, closeTo(10.5, 0.001));
      expect(lines[0].text, 'Chorus line');
      expect(lines[1].time, closeTo(20.5, 0.001));
      expect(lines[1].text, 'Verse line');
      expect(lines[2].time, closeTo(30.5, 0.001));
      expect(lines[2].text, 'Chorus line');

      expect(LyricsParser.findActiveIndex(lines, 5.0), -1);
      expect(LyricsParser.findActiveIndex(lines, 11.0), 0);
      expect(LyricsParser.findActiveIndex(lines, 21.0), 1);
      expect(LyricsParser.findActiveIndex(lines, 35.0), 2);
    });
  });
}
