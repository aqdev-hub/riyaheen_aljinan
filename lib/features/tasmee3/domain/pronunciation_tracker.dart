import 'dart:convert';

import 'package:flutter/services.dart';

/// References are word-aligned Hafs phonetic script, generated from the same
/// text as the Quran reader. The model emits the corresponding vocabulary IDs.
class HafsReferences {
  Map<String, dynamic>? _data;

  Future<void> load() async {
    _data ??= jsonDecode(
      await rootBundle.loadString('assets/recitation/hafs_words.json'),
    ) as Map<String, dynamic>;
  }

  List<String> words(int surah, int ayah) =>
      (_data?['$surah:$ayah'] as List?)?.cast<String>() ?? const [];
}

enum PronunciationIssueKind { vowel, letter, missing }

class PronunciationIssue {
  final int word;
  final PronunciationIssueKind kind;
  const PronunciationIssue(this.word, this.kind);
}

const _vowels = 'َُِ';
const _ids = <int, String>{
  2: 'ء',
  3: 'ب',
  4: 'ت',
  5: 'ث',
  6: 'ج',
  7: 'ح',
  8: 'خ',
  9: 'د',
  10: 'ذ',
  11: 'ر',
  12: 'ز',
  13: 'س',
  14: 'ش',
  15: 'ص',
  16: 'ض',
  17: 'ط',
  18: 'ظ',
  19: 'ع',
  20: 'غ',
  21: 'ف',
  22: 'ق',
  23: 'ك',
  24: 'ل',
  25: 'م',
  26: 'ن',
  27: 'ه',
  28: 'و',
  29: 'ي',
  30: 'ا',
  31: 'ۦ',
  32: 'ۥ',
  33: 'َ',
  34: 'ُ',
  35: 'ِ',
  36: '۪',
  37: 'ـ',
  38: 'ٲ',
  39: 'ڇ',
  40: 'ں',
  41: '۾',
  42: 'ۜ',
  43: 'ؙ',
};

String _canonical(String c) {
  // Elongation length and other tajweed markers are outside this assessment.
  if (c == 'ۦ') return 'ي';
  if (c == 'ۥ') return 'و';
  if ('ـؙ۪ۜ'.contains(c)) return '';
  return c;
}

bool _vowel(String c) => _vowels.contains(c);
bool _consonant(String c) => !_vowel(c) && c != 'ا' && c.isNotEmpty;

class _Symbol {
  final String char;
  final int word;
  const _Symbol(this.char, this.word);
}

class _Observed {
  final String char;
  final double margin;
  const _Observed(this.char, this.margin);
}

/// Aligns short, rolling windows of *acoustically decoded* phonemes. A
/// difference needs matching context on both sides before it can interrupt.
class PronunciationTracker {
  final List<String> references;
  final List<_Observed> _heard = [];
  int _start = 0;
  int _cursor = 0;
  final Set<int> _reported = {};

  /// Number of reference words reached by the acoustic alignment.
  int get cursor => _cursor;

  PronunciationTracker(this.references);

  PronunciationIssue? add(List<int> ids, List<double> margins) {
    if (ids.length != margins.length) return null;
    for (var i = 0; i < ids.length; i++) {
      final c = _canonical(_ids[ids[i]] ?? '');
      if (c.isEmpty) continue;
      if (_heard.isNotEmpty && _heard.last.char == c && 'اوي'.contains(c)) {
        continue;
      }
      _heard.add(_Observed(c, margins[i]));
    }
    if (_heard.length < 5 || _start >= references.length) return null;
    final end = (_start + 32).clamp(0, references.length);
    final expected = <_Symbol>[];
    for (var w = _start; w < end; w++) {
      var previous = '';
      for (final rune in references[w].runes) {
        final c = _canonical(String.fromCharCode(rune));
        if (c.isEmpty || (c == previous && 'اوي'.contains(c))) continue;
        expected.add(_Symbol(c, w));
        previous = c;
      }
    }
    if (expected.isEmpty) return null;
    // At the start there is no preceding word to anchor a substitution.
    // Require a sustained, high-margin consonant mismatch before interrupting.
    if (_start == 0 && !_reported.contains(0)) {
      final target = expected.where((s) => _consonant(s.char)).take(8).toList();
      final heard = _heard.where((s) => _consonant(s.char)).take(8).toList();
      if (target.length == 8 && heard.length == 8 &&
          heard.where((s) => s.margin >= 2.5).length >= 7) {
        var row = List<int>.generate(9, (i) => i);
        for (var i = 1; i <= 8; i++) {
          final next = List<int>.filled(9, 0)..[0] = i;
          for (var j = 1; j <= 8; j++) {
            final sub = row[j - 1] +
                (heard[i - 1].char == target[j - 1].char ? 0 : 1);
            final del = row[j] + 1;
            final ins = next[j - 1] + 1;
            next[j] = sub < del
                ? (sub < ins ? sub : ins)
                : (del < ins ? del : ins);
          }
          row = next;
        }
        if (row[8] >= 5) {
          _reported.add(0);
          return const PronunciationIssue(0, PronunciationIssueKind.letter);
        }
      }
    }
    final n = _heard.length;
    final m = expected.length;
    final wordStartAtEnd = List<int>.filled(m + 1, -1);
    var wordStart = 0;
    for (var j = 1; j <= m; j++) {
      if (j == m || expected[j].word != expected[j - 1].word) {
        wordStartAtEnd[j] = wordStart;
        wordStart = j;
      }
    }
    final costs = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    final moves = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    int penalty(String c) => _vowel(c) ? 1 : 2;
    for (var j = 1; j <= m; j++) {
      costs[0][j] = costs[0][j - 1] + penalty(expected[j - 1].char);
      moves[0][j] = 2;
      final start = wordStartAtEnd[j];
      if (start >= 0 && costs[0][start] + 4 < costs[0][j]) {
        costs[0][j] = costs[0][start] + 4;
        moves[0][j] = 4;
      }
    }
    for (var i = 1; i <= n; i++) {
      costs[i][0] = costs[i - 1][0] + penalty(_heard[i - 1].char);
      moves[i][0] = 3;
      for (var j = 1; j <= m; j++) {
        final h = _heard[i - 1].char;
        final e = expected[j - 1].char;
        final sub = h == e ? 0 : (_vowel(h) && _vowel(e) ? 1 : 3);
        var best = costs[i - 1][j - 1] + sub;
        var move = 1;
        final del = costs[i][j - 1] + penalty(e);
        final ins = costs[i - 1][j] + penalty(h);
        if (del < best) {
          best = del;
          move = 2;
        }
        if (ins < best) {
          best = ins;
          move = 3;
        }
        // A whole skipped word is one event. Charging per phoneme can
        // otherwise force the alignment through the wrong ayah.
        final start = wordStartAtEnd[j];
        if (start >= 0 && costs[i][start] + 4 < best) {
          best = costs[i][start] + 4;
          move = 4;
        }
        costs[i][j] = best;
        moves[i][j] = move;
      }
    }
    var j = 0;
    for (var k = 1; k <= m; k++) {
      if (costs[n][k] <= costs[n][j]) j = k;
    }
    var i = n;
    final path = <(int, int, int)>[];
    while (i > 0 || j > 0) {
      final move = moves[i][j];
      if (move == 1) {
        path.add((move, i - 1, j - 1));
        i--;
        j--;
      } else if (move == 2) {
        path.add((move, i, j - 1));
        j--;
      } else if (move == 3) {
        path.add((move, i - 1, j));
        i--;
      } else if (move == 4) {
        final start = wordStartAtEnd[j];
        while (j > start) {
          path.add((2, i, j - 1));
          j--;
        }
      } else {
        break;
      }
    }
    final aligned = path.reversed.toList();
    // A word is reached only when its final consonant and most of its
    // consonants have acoustic matches. Keep the cursor monotonic across
    // overlapping windows. Final short vowels can be omitted at a stop.
    final consonants = <int, int>{};
    final matched = <int, Set<int>>{};
    for (var e = 0; e < expected.length; e++) {
      if (_consonant(expected[e].char)) {
        consonants[expected[e].word] = (consonants[expected[e].word] ?? 0) + 1;
      }
    }
    for (final (move, h, e) in aligned) {
      if (move == 1 &&
          _consonant(expected[e].char) &&
          _heard[h].char == expected[e].char) {
        matched.putIfAbsent(expected[e].word, () => <int>{}).add(e);
      }
    }
    for (var w = _start; w < end; w++) {
      final count = consonants[w] ?? 0;
      final hits = matched[w];
      if (count == 0 || hits == null || hits.length * 5 < count * 3) continue;
      final lastConsonant = expected.lastIndexWhere(
          (s) => s.word == w && _consonant(s.char));
      if (hits.contains(lastConsonant) && w + 1 > _cursor) _cursor = w + 1;
    }
    bool exactConsonant(int p) {
      final (move, h, e) = aligned[p];
      return move == 1 &&
          _consonant(expected[e].char) &&
          _heard[h].char == expected[e].char;
    }

    // A skipped ayah can span several consecutive deleted words. Confirm
    // the whole gap using context outside the gap.
    for (var p = 0; p < aligned.length; p++) {
      if (aligned[p].$1 != 2) continue;
      final start = p;
      var consonantCount = 0;
      while (p < aligned.length && aligned[p].$1 == 2) {
        if (_consonant(expected[aligned[p].$3].char)) consonantCount++;
        p++;
      }
      final stop = p;
      final word = expected[aligned[start].$3].word;
      if (consonantCount < 2 || _reported.contains(word)) continue;
      var before = 0;
      var after = 0;
      for (var q = start - 1; q >= 0 && q >= start - 8; q--) {
        if (exactConsonant(q)) before++;
      }
      for (var q = stop; q < aligned.length && q < stop + 12; q++) {
        if (exactConsonant(q)) after++;
      }
      if (after >= 3 && (before >= 1 || word == _start)) {
        _reported.add(word);
        return PronunciationIssue(word, PronunciationIssueKind.missing);
      }
    }

    for (var p = 0; p < aligned.length; p++) {
      final (move, h, e) = aligned[p];
      if (move != 1) continue;
      final a = _heard[h].char;
      final b = expected[e].char;
      if (_reported.contains(expected[e].word) ||
          a == b || !_vowel(a) || !_vowel(b) || _heard[h].margin < 1.0) {
        continue;
      }
      var before = 0;
      var after = 0;
      for (var q = p - 1; q >= 0 && q >= p - 5; q--) {
        if (exactConsonant(q)) {
          before++;
          break;
        }
      }
      for (var q = p + 1; q < aligned.length && q <= p + 7; q++) {
        if (exactConsonant(q)) after++;
      }
      // Final vowels can change at a stop. Require continuation in the next
      // word before treating a word-final vowel as an error.
      final word = expected[e].word;
      final finalVowel = e + 1 == m || expected[e + 1].word != word;
      if (before > 0 && after >= (finalVowel ? 2 : 1)) {
        _reported.add(word);
        return PronunciationIssue(word, PronunciationIssueKind.vowel);
      }
    }
    // A skipped word or a changed consonant needs stronger evidence than a
    // vowel substitution. Require surrounding consonants from the audio.
    final changes = <int, List<int>>{};
    for (var p = 0; p < aligned.length; p++) {
      final (move, h, e) = aligned[p];
      if (move == 2 && _consonant(expected[e].char)) {
        changes.putIfAbsent(expected[e].word, () => []).add(p);
      } else if (move == 1 &&
          _consonant(expected[e].char) &&
          _consonant(_heard[h].char) &&
          expected[e].char != _heard[h].char &&
          _heard[h].margin >= 2.5) {
        changes.putIfAbsent(expected[e].word, () => []).add(p);
      }
    }
    for (final entry in changes.entries) {
      if (_reported.contains(entry.key)) continue;
      final positions = entry.value;
      final firstChange = positions.first;
      final lastChange = positions.last;
      var before = 0;
      var after = 0;
      for (var p = firstChange - 1; p >= 0 && p >= firstChange - 8; p--) {
        if (exactConsonant(p)) before++;
      }
      for (var p = lastChange + 1;
          p < aligned.length && p <= lastChange + 12;
          p++) {
        if (exactConsonant(p)) after++;
      }
      final allDeleted = positions.every((p) => aligned[p].$1 == 2);
      if (positions.length >= 2 &&
          after >= 3 &&
          (before >= 1 || entry.key == _start)) {
        _reported.add(entry.key);
        return PronunciationIssue(
            entry.key,
            allDeleted
                ? PronunciationIssueKind.missing
                : PronunciationIssueKind.letter);
      }
      if (positions.length == 1 && !allDeleted && before >= 1 && after >= 2) {
        _reported.add(entry.key);
        return PronunciationIssue(entry.key, PronunciationIssueKind.letter);
      }
    }
    // Drop an already aligned prefix, keeping two words of context.
    var lastWord = _start;
    for (final (move, h, e) in aligned) {
      if (move == 1 &&
          _heard[h].char == expected[e].char &&
          _consonant(expected[e].char)) {
        lastWord = expected[e].word;
      }
    }
    final commit = lastWord - 2;
    if (commit > _start) {
      var consumed = 0;
      for (final (move, h, e) in aligned) {
        if (expected[e.clamp(0, m - 1)].word >= commit) break;
        if (move != 2) consumed = h + 1;
      }
      if (consumed > 0) {
        _heard.removeRange(0, consumed);
        _start = commit;
      }
    }
    // Unreliable input must not grow an unbounded alignment matrix.
    if (_heard.length > 240) _heard.removeRange(0, _heard.length - 120);
    return null;
  }
}
