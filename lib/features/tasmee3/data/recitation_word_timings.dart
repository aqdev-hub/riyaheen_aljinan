import 'dart:convert';

import 'package:flutter/services.dart';

/// Word timestamps for the Husary Muallim EveryAyah recording.
/// Each packed tuple is [wordStart, wordEnd, startMs, endMs], with zero-based
/// word indices and an exclusive wordEnd.
class WordClipRange {
  final int startMs;
  final int endMs;
  final int wordCount;

  const WordClipRange(this.startMs, this.endMs, this.wordCount);
}

class RecitationWordTimings {
  RecitationWordTimings._();
  static final RecitationWordTimings instance = RecitationWordTimings._();

  static const String assetPath =
      'assets/audio_timing/Husary_Muallim_128kbps.json';

  Future<List<dynamic>>? _data;

  Future<List<dynamic>> _load() => _data ??= rootBundle
      .loadString(assetPath)
      .then((raw) => jsonDecode(raw) as List<dynamic>);

  /// Returns a precise clip beginning at [firstWord] and covering at most
  /// [maxWords]. Falls back to null when the timestamps group words too widely
  /// to honor the short-correction limit.
  Future<WordClipRange?> clipRange({
    required int surah,
    required int ayah,
    required int firstWord,
    int maxWords = 2,
  }) async {
    if (surah < 1 || surah > 114 || ayah < 1 || firstWord < 0 || maxWords < 1) {
      return null;
    }
    final data = await _load();
    if (surah > data.length) return null;
    final surahRows = data[surah - 1];
    if (surahRows is! List || ayah > surahRows.length) return null;
    final packed = surahRows[ayah - 1];
    if (packed is! List || packed.length % 4 != 0) return null;

    final segments = <(int, int, int, int)>[];
    for (var i = 0; i < packed.length; i += 4) {
      final values = packed.skip(i).take(4).toList();
      if (values.any((value) => value is! int)) return null;
      segments.add((
        values[0] as int,
        values[1] as int,
        values[2] as int,
        values[3] as int
      ));
    }

    final firstAt = segments.indexWhere((segment) => segment.$1 == firstWord);
    if (firstAt < 0) return null;
    final first = segments[firstAt];
    var covered = first.$2 - first.$1;
    if (covered < 1 || covered > maxWords) return null;
    var endMs = first.$4;
    var endWord = first.$2;

    for (var i = firstAt + 1; i < segments.length && covered < maxWords; i++) {
      final next = segments[i];
      if (next.$1 != endWord || next.$2 - firstWord > maxWords) break;
      // A teaching recording may pause for several seconds between words.
      // Keep the correction on the first side of that pause.
      if (next.$3 - endMs > 300) break;
      final nextCount = next.$2 - next.$1;
      if (nextCount < 1 || covered + nextCount > maxWords) break;
      covered += nextCount;
      endWord = next.$2;
      endMs = next.$4;
    }
    return WordClipRange(first.$3, endMs, covered);
  }
}
