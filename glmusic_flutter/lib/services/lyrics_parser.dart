import '../models/music.dart';

/// High-precision YRC (word-by-word) and LRC parser ported from glMusic LyricsService.
class LyricsParser {
  static final RegExp _offsetRegex = RegExp(r'^\[offset:\s*([+-]?\d+)\s*\]$', caseSensitive: false);
  static final RegExp _yrcLineRegex = RegExp(r'^\[(\d+),(\d+)\](.*)$');
  static final RegExp _yrcWordRegex = RegExp(r'\((\d+),(\d+)(?:,\d+)?\)([^()]*)');
  static final RegExp _lrcTimeRegex = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');

  static List<LyricLine> parse({
    String? yrc,
    String? lrc,
    String? translation,
  }) {
    if (yrc != null && yrc.trim().isNotEmpty) {
      final yrcLines = parseYrc(yrc, translation: translation);
      if (yrcLines.isNotEmpty) return yrcLines;
    }
    return parseLrc(lrc, translation: translation);
  }

  static List<LyricLine> parseYrc(String yrc, {String? translation}) {
    if (yrc.trim().isEmpty) return const [];

    final lines = <LyricLine>[];
    double fileOffsetSec = 0.0;

    for (final rawLine in yrc.split('\n')) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;

      final offsetMatch = _offsetRegex.firstMatch(trimmed);
      if (offsetMatch != null) {
        final offsetMs = int.tryParse(offsetMatch.group(1)!) ?? 0;
        fileOffsetSec = offsetMs / 1000.0;
        continue;
      }

      final lineMatch = _yrcLineRegex.firstMatch(trimmed);
      if (lineMatch == null) continue;

      final lineStartMs = int.tryParse(lineMatch.group(1)!) ?? 0;
      final lineDurMs = int.tryParse(lineMatch.group(2)!) ?? 0;
      final body = lineMatch.group(3) ?? '';

      final lineStartSec = (lineStartMs / 1000.0 + fileOffsetSec).clamp(0.0, double.infinity);
      final lineDurSec = lineDurMs / 1000.0;

      final words = <LyricWord>[];
      final textBuf = StringBuffer();

      for (final wm in _yrcWordRegex.allMatches(body)) {
        final wStartMs = int.tryParse(wm.group(1)!) ?? 0;
        final wDurMs = int.tryParse(wm.group(2)!) ?? 0;
        final wText = wm.group(3) ?? '';
        if (wText.isEmpty) continue;
        final wStartSec = (wStartMs / 1000.0 + fileOffsetSec).clamp(0.0, double.infinity);
        words.add(LyricWord(
          time: wStartSec,
          duration: wDurMs / 1000.0,
          text: wText,
        ));
        textBuf.write(wText);
      }

      final cleanText = textBuf.toString().trim();
      if (cleanText.isEmpty) continue;

      int startWord = 0;
      int endWord = words.length;
      while (startWord < endWord && words[startWord].text.trim().isEmpty) {
        startWord++;
      }
      while (endWord > startWord && words[endWord - 1].text.trim().isEmpty) {
        endWord--;
      }
      final trimmedWords = (startWord == 0 && endWord == words.length)
          ? words
          : (startWord < endWord ? words.sublist(startWord, endWord) : words);

      lines.add(LyricLine(
        time: lineStartSec,
        text: cleanText,
        duration: lineDurSec > 0 ? lineDurSec : 4.0,
        words: trimmedWords,
      ));
    }

    if (lines.isEmpty) return const [];
    lines.sort((a, b) => a.time.compareTo(b.time));
    return _attachTranslations(lines, translation);
  }

  static List<LyricLine> parseLrc(String? lrc, {String? translation}) {
    if (lrc == null || lrc.trim().isEmpty) return const [];

    final entries = <_RawLrcEntry>[];
    double fileOffsetSec = 0.0;

    for (final rawLine in lrc.split('\n')) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;

      final offsetMatch = _offsetRegex.firstMatch(trimmed);
      if (offsetMatch != null) {
        final offsetMs = int.tryParse(offsetMatch.group(1)!) ?? 0;
        fileOffsetSec = offsetMs / 1000.0;
        continue;
      }

      final matches = _lrcTimeRegex.allMatches(trimmed).toList();
      if (matches.isEmpty) continue;

      final lastMatchEnd = matches.last.end;
      final text = trimmed.substring(lastMatchEnd).trim();
      if (text.isEmpty) continue;

      for (final m in matches) {
        final timeSec = _parseTimestampMatch(m) + fileOffsetSec;
        entries.add(_RawLrcEntry(timeSec < 0 ? 0.0 : timeSec, text));
      }
    }

    if (entries.isEmpty) return const [];
    entries.sort((a, b) => a.time.compareTo(b.time));

    final lines = <LyricLine>[];
    for (int i = 0; i < entries.length; i++) {
      final cur = entries[i];
      double dur = 5.0;
      if (i + 1 < entries.length) {
        final diff = entries[i + 1].time - cur.time;
        dur = diff.clamp(0.5, 12.0);
      }
      lines.add(LyricLine(
        time: cur.time,
        text: cur.text,
        duration: dur,
      ));
    }

    return _attachTranslations(lines, translation);
  }

  static List<LyricLine> _attachTranslations(
    List<LyricLine> lines,
    String? translation,
  ) {
    if (translation == null || translation.trim().isEmpty) return lines;

    final transEntries = <_RawLrcEntry>[];
    for (final rawLine in translation.split('\n')) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;
      final matches = _lrcTimeRegex.allMatches(trimmed).toList();
      if (matches.isEmpty) continue;
      final text = trimmed.substring(matches.last.end).trim();
      if (text.isEmpty || text == '//') continue;
      for (final m in matches) {
        transEntries.add(_RawLrcEntry(_parseTimestampMatch(m), text));
      }
    }
    if (transEntries.isEmpty) return lines;
    transEntries.sort((a, b) => a.time.compareTo(b.time));

    return lines.map((line) {
      String? bestTrans;
      double bestDelta = 0.251;
      for (final te in transEntries) {
        final delta = (te.time - line.time).abs();
        if (delta < bestDelta) {
          bestDelta = delta;
          bestTrans = te.text;
        }
        if (te.time > line.time + 0.3) break;
      }
      if (bestTrans == null) return line;
      return LyricLine(
        time: line.time,
        text: line.text,
        translation: bestTrans,
        duration: line.duration,
        words: line.words,
      );
    }).toList();
  }

  static double _parseTimestampMatch(RegExpMatch match) {
    final m = int.parse(match.group(1)!);
    final s = int.parse(match.group(2)!);
    final msRaw = match.group(3) ?? '000';
    final msPadded = msRaw.padRight(3, '0').substring(0, 3);
    final ms = int.parse(msPadded);
    return m * 60.0 + s + (ms / 1000.0);
  }

  /// O(log n) binary search for active lyric line index at [timeSec].
  static int findActiveIndex(List<LyricLine> lines, double timeSec) {
    if (lines.isEmpty) return -1;
    final target = timeSec + 0.08;
    if (target < lines.first.time) return -1;

    int low = 0;
    int high = lines.length - 1;
    int result = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (lines[mid].time <= target) {
        result = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return result;
  }
}

class _RawLrcEntry {
  final double time;
  final String text;
  const _RawLrcEntry(this.time, this.text);
}
