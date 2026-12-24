import 'package:flutter_test/flutter_test.dart';
import 'package:riyaheen_aljinan/features/quran/domain/entities/tafsir.dart';
import 'package:riyaheen_aljinan/features/quran/domain/entities/tajweed_annotation.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/halaqa_models.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/memorization_logic.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/recitation_matcher.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/tasmee_grading.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/word_tokenizer.dart';

void main() {
  test('حدود التقدير', () {
    expect(gradeFor(100), TasmeeGrade.excellent);
    expect(gradeFor(97), TasmeeGrade.excellent);
    expect(gradeFor(96.9), TasmeeGrade.veryGood);
    expect(gradeFor(85), TasmeeGrade.good);
    expect(gradeFor(70), TasmeeGrade.acceptable);
    expect(gradeFor(40), TasmeeGrade.repeat);
  });

  test('درجة الآية: خصم الزيادة والتلقين وعدم النزول عن صفر', () {
    const a = AyahScore(surah: 1, ayah: 1, total: 10, correct: 9, wrong: 1, missing: 0, extras: 0, prompted: false);
    expect(a.percent, closeTo(90, 1e-9));
    const b = AyahScore(surah: 1, ayah: 2, total: 10, correct: 9, wrong: 1, missing: 0, extras: 2, prompted: true);
    expect(b.percent, closeTo(84, 1e-9));
    const z = AyahScore(surah: 1, ayah: 3, total: 4, correct: 0, wrong: 2, missing: 2, extras: 9, prompted: true);
    expect(z.percent, 0);
    expect(overallPercent([a, b]), closeTo(87, 1e-9));
  });

  test('مقاطعات المعلّم تخصم 4 لكل مرة', () {
    const s = AyahScore(surah: 1, ayah: 1, total: 10, correct: 10, wrong: 0, missing: 0, extras: 0, prompted: true, corrections: 2);
    expect(s.percent, closeTo(89, 1e-9));
  });

  test('مستويات الثبات والاستحقاق', () {
    expect(nextLevel(0, 95), 1);
    expect(nextLevel(5, 99), 5);
    expect(nextLevel(3, 80), 3);
    expect(nextLevel(3, 60), 2);
    expect(nextLevel(1, 40), 1);
    final now = DateTime(2026, 11, 29);
    AyahMemory m(int level, int daysAgo) => AyahMemory(level: level, lastPercent: 90, lastReviewed: now.subtract(Duration(days: daysAgo)), attempts: 1);
    expect(isDue(m(2, 2), now), isFalse);
    expect(isDue(m(2, 3), now), isTrue);
    final range = suggestReviewRange({'2:5': m(1, 2), '2:6': m(1, 2), '2:9': m(1, 5), '1:1': m(3, 1)}, now)!;
    expect(range.from, const AyahRef(2, 5));
    expect(range.to, const AyahRef(2, 6));
    expect(suggestReviewRange({'1:1': m(3, 1)}, now), isNull);
    expect(AyahMemory.fromJson(m(2, 4).toJson())!.level, 2);
    expect(AyahMemory.fromJson({'l': 'x'}), isNull);
  });

  test('تقرير التسميع: درجات الآيات والزيادة وأحكام التجويد في الكلمة الخاطئة', () {
    const t1 = 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ';
    const t2 = 'ٱلرَّحْمَٰنِ ٱلرَّحِيمِ';
    final w1 = tokenizeAyah(t1);
    final w2 = tokenizeAyah(t2);
    final ayahs = [
      HalaqaAyah(surah: 1, ayah: 2, text: t1, words: w1, tajweed: const [TajweedAnnotation(start: 20, end: 24, rule: 'madd_2')], offset: 0),
      HalaqaAyah(surah: 1, ayah: 3, text: t2, words: w2, tajweed: const [], offset: w1.length),
    ];
    final expected = [for (final a in ayahs) for (final w in a.words) w.norm];
    final m = matchRecitation(expectedNorm: expected, heardNorm: heardWords('الحمد لله ملك العالمين الرحمن الرحيم الرحيم'), finalize: true);
    final r = buildHalaqaReport(
      config: const HalaqaConfig(mode: HalaqaMode.tasmee, from: AyahRef(1, 2), to: AyahRef(1, 3)),
      ayahs: ayahs,
      match: m,
      hints: 1,
      prompted: {0},
      ruleLabel: (k) => 'حكم:$k',
      fromTalqeen: false,
    );
    expect(r.scores[0].wrong, 1);
    expect(r.scores[0].prompted, isTrue);
    expect(r.scores[1].extras, 1);
    expect(r.scores[1].correct, 2);
    expect(r.extrasOf(1).length, 1);
    expect(r.extrasOf(0), isEmpty);
    expect(r.tajweedNotes[2], contains('حكم:madd_2'));
  });
}
