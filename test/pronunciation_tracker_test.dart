import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/pronunciation_tracker.dart';

const _phonemeIds = <String, int>{
  'ء': 2, 'ب': 3, 'ت': 4, 'ث': 5, 'ج': 6, 'ح': 7,
  'خ': 8, 'د': 9, 'ذ': 10, 'ر': 11, 'ز': 12, 'س': 13,
  'ش': 14, 'ص': 15, 'ض': 16, 'ط': 17, 'ظ': 18, 'ع': 19,
  'غ': 20, 'ف': 21, 'ق': 22, 'ك': 23, 'ل': 24, 'م': 25,
  'ن': 26, 'ه': 27, 'و': 28, 'ي': 29, 'ا': 30, 'ۦ': 31,
  'ۥ': 32, 'َ': 33, 'ُ': 34, 'ِ': 35, 'ٲ': 38, 'ڇ': 39,
  'ں': 40, '۾': 41,
};

List<int> _encode(List<String> words) => [
  for (final c in words.join().split(''))
    if (_phonemeIds.containsKey(c)) _phonemeIds[c]!,
];

void main() {
  test('Husary Fatiha device traces do not interrupt correct recitation', () {
    // Phoneme IDs and margins from the Android streaming interpreter.
    // Audio source: Husary Muallim, everyayah.com. No audio is bundled here.
    final refs = jsonDecode(
      File('assets/recitation/hafs_words.json').readAsStringSync(),
    ) as Map;
    final traces = jsonDecode(
      File('test/fixtures/husary_fatiha_phonemes.json').readAsStringSync(),
    ) as Map;
    for (final entry in traces.entries) {
      final tracker =
          PronunciationTracker((refs['1:${entry.key}'] as List).cast<String>());
      for (final chunk in entry.value as List) {
        expect(
          tracker.add(
            (chunk['ids'] as List).cast<int>(),
            (chunk['margins'] as List)
                .map((x) => (x as num).toDouble())
                .toList(),
          ),
          isNull,
          reason: 'Ayah ${entry.key}',
        );
      }
      expect(tracker.cursor, (refs['1:${entry.key}'] as List).length,
          reason: 'Reached all words in ayah ${entry.key}');
    }
  });

  // Decoded on an Android device from Husary's first ayah of Al-Fatiha.
  const recordingIds = [
    3,
    35,
    13,
    25,
    35,
    24,
    24,
    33,
    30,
    30,
    27,
    35,
    11,
    11,
    33,
    7,
    25,
    33,
    30,
    30,
    26,
    35,
    11,
    11,
    33,
    7,
    35,
    31,
    31,
    25,
  ];
  const recordingReference = [
    'بِسمِ',
    'للَااهِ',
    'ررَحمَاانِ',
    'ررَحِۦۦۦۦم',
  ];

  test('recorded correct recitation does not interrupt', () {
    final tracker = PronunciationTracker(recordingReference);
    for (var i = 0; i < recordingIds.length; i += 5) {
      final end = (i + 5).clamp(0, recordingIds.length);
      final chunk = recordingIds.sublist(i, end);
      expect(tracker.add(chunk, List<double>.filled(chunk.length, 10)), isNull);
    }
    expect(tracker.cursor, recordingReference.length);
  });

  test('detects a changed reference vowel against the recorded trace', () {
    final altered = [...recordingReference]..[0] = 'بَسمِ';
    final tracker = PronunciationTracker(altered);
    final issue =
        tracker.add(recordingIds, List<double>.filled(recordingIds.length, 10));
    expect(issue?.word, 0);
    expect(issue?.kind, PronunciationIssueKind.vowel);
  });

  test('detects an omitted word with surrounding acoustic context', () {
    final tracker = PronunciationTracker([
      'ءَلحَمدُ',
      'بَتِثُ',
      'لِللَااهِ',
      'رَببِ',
      'لعَاالَمِۦۦۦۦن',
    ]);
    final ids = [
      2,
      33,
      24,
      7,
      33,
      25,
      9,
      34,
      24,
      35,
      24,
      24,
      33,
      30,
      30,
      27,
      35,
      11,
      33,
      3,
      3,
      35,
      24,
      19,
      33,
      30,
      30,
      24,
      33,
      25,
      35,
      31,
      31,
      26,
    ];
    final issue = tracker.add(ids, List<double>.filled(ids.length, 10));
    expect(issue?.word, 1);
    expect(issue?.kind, PronunciationIssueKind.missing);
  });

  test('detects an acoustic short-vowel substitution with context', () {
    final tracker = PronunciationTracker(['بَتِثُجَح']);
    final ids = [3, 34, 4, 35, 5, 34, 6, 33, 7];
    final issue = tracker.add(ids, List<double>.filled(ids.length, 2));
    expect(issue?.word, 0);
    expect(issue?.kind, PronunciationIssueKind.vowel);
  });

  test('accepts matching phonemes and ignores uncertain substitutions', () {
    final correct = [3, 33, 4, 35, 5, 34, 6, 33, 7];
    final tracker = PronunciationTracker(['بَتِثُجَح']);
    expect(
        tracker.add(correct, List<double>.filled(correct.length, 2)), isNull);
    final uncertain = PronunciationTracker(['بَتِثُجَح']);
    correct[1] = 34;
    final margins = List<double>.filled(correct.length, 2)..[1] = 0.2;
    expect(uncertain.add(correct, margins), isNull);
  });

  test('does not flag a stopped word without continuation', () {
    final tracker = PronunciationTracker(['بَتِ', 'ثُجَح']);
    expect(tracker.add([3, 33, 4, 34], [2, 2, 2, 2]), isNull);
  });

  test('does not flag elongation length as a vowel error', () {
    final tracker = PronunciationTracker(['بِۦۦۦتُ', 'ثَج']);
    expect(
        tracker
            .add([3, 35, 31, 31, 4, 34, 5, 33, 6], List<double>.filled(9, 2)),
        isNull);
  });

  test('detects a skipped ayah from the Hafs reference with following context', () {
    final refs = jsonDecode(
      File('assets/recitation/hafs_words.json').readAsStringSync(),
    ) as Map;
    final first = (refs['98:1'] as List).cast<String>();
    final skipped = (refs['98:2'] as List).cast<String>();
    final next = (refs['98:3'] as List).cast<String>();
    final spoken = _encode(first + next);
    final tracker = PronunciationTracker(first + skipped + next);
    PronunciationIssue? issue;
    for (var i = 0; i < spoken.length && issue == null; i += 5) {
      final chunk = spoken.sublist(i, (i + 5).clamp(0, spoken.length));
      issue = tracker.add(chunk, List<double>.filled(chunk.length, 10));
    }
    expect(issue?.kind, PronunciationIssueKind.missing);
    expect(issue?.word, first.length);
  });

  test('flags a different surah read at the beginning of a session', () {
    final refs = jsonDecode(
      File('assets/recitation/hafs_words.json').readAsStringSync(),
    ) as Map;
    final expected = (refs['98:1'] as List).cast<String>();
    final spoken = _encode((refs['112:1'] as List).cast<String>());
    final tracker = PronunciationTracker(expected);
    PronunciationIssue? issue;
    for (var i = 0; i < spoken.length && issue == null; i += 5) {
      final chunk = spoken.sublist(i, (i + 5).clamp(0, spoken.length));
      issue = tracker.add(chunk, List<double>.filled(chunk.length, 10));
    }
    expect(issue, isNotNull);
    expect(issue!.word, 0);
  });
}
