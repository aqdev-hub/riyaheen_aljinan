import 'package:flutter_test/flutter_test.dart';
import 'package:riyaheen_aljinan/features/quran/domain/entities/tafsir.dart';
import 'package:riyaheen_aljinan/features/quran/domain/entities/tajweed_annotation.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/halaqa_models.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/recitation_matcher.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/scope_logic.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/word_tokenizer.dart';

void main() {
  test('المتابعة الصوتية تبقي الكلمات اللاحقة معلقة حتى نطقها', () {
    final live = matchPronunciation(
      length: 5,
      cursor: 3,
      issues: const {1: WordStatus.wrong, 2: WordStatus.missing},
    );
    expect(live.cursor, 3);
    expect(live.words.map((w) => w.status), [
      WordStatus.correct, WordStatus.wrong, WordStatus.missing,
      WordStatus.pending, WordStatus.pending,
    ]);
    final finalResult = matchPronunciation(
      length: 5,
      cursor: 3,
      issues: const {1: WordStatus.wrong, 2: WordStatus.missing},
      finalize: true,
    );
    expect(finalResult.missing, 3);
    expect(finalResult.correct, 1);
  });

  // ثلاث آيات من الفاتحة (2 و3 و4)
  const texts = [
    'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ',
    'ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
    'مَٰلِكِ يَوْمِ ٱلدِّينِ'
  ];
  final ayahs = <HalaqaAyah>[];
  var offset = 0;
  for (var i = 0; i < texts.length; i++) {
    final w = tokenizeAyah(texts[i]);
    ayahs.add(HalaqaAyah(
        surah: 1,
        ayah: i + 2,
        text: texts[i],
        words: w,
        tajweed: const <TajweedAnnotation>[],
        offset: offset));
    offset += w.length;
  }
  final all = [
    for (final a in ayahs)
      for (final w in a.words) w.norm
  ];

  MatchResult live(List<String> expected, String heard,
          {bool finalize = false}) =>
      matchRecitation(
          expectedNorm: expected,
          heardNorm: heardWords(heard),
          strictness: Strictness.strict,
          finalize: finalize);

  test('الخطأ يُؤكَّد بعد كلمتين صحيحتين تاليتين لا قبلهما', () {
    // «رب» ← «ملك» في الآية الأولى، ثم نقرأ كلمتين فقط: لا يُؤكَّد بعد
    expect(firstConfirmedMistake(live(all, 'الحمد لله ملك العالمين')), isNull);
    // بعد قراءة الآية التالية كلها صار مؤكَّدًا عند الفهرس 2
    expect(
        firstConfirmedMistake(
            live(all, 'الحمد لله ملك العالمين الرحمن الرحيم')),
        2);
    // استثناء الآية التي استنفدت مرات التصحيح
    expect(
        firstConfirmedMistake(live(all, 'الحمد لله ملك العالمين الرحمن الرحيم'),
            skip: (i) => true),
        isNull);
  });

  test('تخطي آية كاملة يُكتشف بعد تطابق كلمتين من الآية التالية', () {
    final skipped = live(all, 'الحمد لله رب العالمين مالك يوم الدين');
    expect(skipped.words[4].status, WordStatus.missing);
    expect(skipped.words[5].status, WordStatus.missing);
    expect(firstConfirmedMistake(skipped), 4);
  });

  test('سيناريو كامل: خطأ في الآية الثانية ثم تصحيح الشيخ ثم إعادة الآية', () {
    // الطالب: الآية 2 صحيحة، وفي الآية 3 يقول «الرحمن الرحمن» ثم يكمل الآية 4
    final first =
        live(all, 'الحمد لله رب العالمين الرحمن الرحمن مالك يوم الدين');
    final k = firstConfirmedMistake(first);
    expect(k, 5); // «الرحيم» خاطئة (فهرس عام 5)
    // نجمّد ما قبل الآية 3 (الفهرس العام 4) ونبدأ النطاق الحي منها
    final a = ayahs[1];
    final frozen = first.words.sublist(0, a.offset);
    expect(frozen.length, 4);
    expect(frozen.every((w) => w.status == WordStatus.correct), isTrue);
    final frozenExtras = [
      for (final e in first.extras)
        if (e.afterIndex < a.offset) e
    ];
    final scopeExpected = all.sublist(a.offset);
    expect(scopeExpected.length, 2 + 3);
    // يعيد الآية 3 كاملة صحيحة ثم يتم الآية 4
    final redo =
        live(scopeExpected, 'الرحمن الرحيم مالك يوم الدين', finalize: true);
    final merged = mergeScope(
        frozen: frozen,
        frozenExtras: frozenExtras,
        live: redo,
        scopeStart: a.offset);
    expect(merged.words.length, all.length);
    expect(merged.cursor, all.length);
    expect(merged.correct, all.length);
    final report = buildHalaqaReport(
      config: const HalaqaConfig(
          mode: HalaqaMode.tasmee, from: AyahRef(1, 2), to: AyahRef(1, 4)),
      ayahs: ayahs,
      match: merged,
      hints: 0,
      prompted: {1},
      ruleLabel: (r) => r,
      fromTalqeen: false,
      corrections: const {1: 1},
    );
    expect(report.scores[0].percent, 100);
    // الآية المصحَّحة: 100 − 3 (لُقِّنت) − 4 (مقاطعة) = 93
    expect(report.scores[1].percent, closeTo(93, 1e-9));
    expect(report.scores[2].percent, 100);
    expect(report.totalCorrections, 1);
  });

  test('دمج الزوائد بفهارس عامة', () {
    final frozenExtras = [const ExtraWord(0, 'س')];
    final lv = live(['الرحمن', 'الرحيم'], 'الرحمن يا الرحيم', finalize: true);
    final m = mergeScope(frozen: [
      const WordResult(WordStatus.correct, 'x'),
      const WordResult(WordStatus.correct, 'y')
    ], frozenExtras: frozenExtras, live: lv, scopeStart: 2);
    expect(m.extras.length, 2);
    expect(m.extras.last.afterIndex, 2 + lv.extras.first.afterIndex);
    expect(m.words.length, 4);
  });
}
