import 'package:flutter_test/flutter_test.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/recitation_matcher.dart';
import 'package:riyaheen_aljinan/features/tasmee3/domain/word_tokenizer.dart';

List<String> _exp(String t) => [for (final w in tokenizeAyah(t)) w.norm];

MatchResult _run(List<String> expected, String heard,
        {bool finalize = true, Strictness s = Strictness.normal}) =>
    matchRecitation(
        expectedNorm: expected,
        heardNorm: heardWords(heard),
        strictness: s,
        finalize: finalize);

void main() {
  const fatiha2 = 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَٰلَمِينَ';
  final e = _exp(fatiha2);

  test('التقطيع: 4 كلمات والرسم العثماني يطابق الإملائي', () {
    expect(e.length, 4);
    expect(_run(e, 'الحمد لله رب العالمين').correct, 4);
  });

  test('كلمة ناقصة', () {
    final r = _run(e, 'الحمد رب العالمين');
    expect(r.missing, 1);
    expect(r.words[1].status, WordStatus.missing);
    expect(r.correct, 3);
  });

  test('كلمة خاطئة', () {
    final r = _run(e, 'الحمد لله ملك العالمين');
    expect(r.wrong, 1);
    expect(r.words[2].status, WordStatus.wrong);
  });

  test('كلمة زائدة', () {
    final r = _run(e, 'الحمد لله لله رب العالمين');
    expect(r.extras.length, 1);
    expect(r.correct, 4);
  });

  test('تسميع جارٍ: ما لم يُقرأ بعد pending، وعند الإنهاء ناقص', () {
    final live = _run(e, 'الحمد لله', finalize: false);
    expect(live.cursor, 2);
    expect(live.words[2].status, WordStatus.pending);
    expect(_run(e, 'الحمد لله').missing, 2);
  });

  test('لم يُسمع شيء', () {
    final r =
        matchRecitation(expectedNorm: e, heardNorm: const [], finalize: false);
    expect(r.cursor, 0);
    expect(r.words.every((w) => w.status == WordStatus.pending), isTrue);
  });

  test('تتابع سجل Android: نهاية البسملة لا تجعل بداية الحمد خطأ في بسم', () {
    final basmala = _exp('بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ');
    final initial = matchRecitation(
      expectedNorm: basmala,
      heardNorm: heardWords('بسم الله الرحمن الرحيم'),
      finalize: false,
    );
    expect(initial.cursor, 4);
    // الفرضية الفارغة لا تضيف كلمات؛ النص المحفوظ لا يزال أربعة.
    final afterEmpty = matchRecitation(
      expectedNorm: basmala,
      heardNorm: heardWords('بسم الله الرحمن الرحيم'),
      finalize: false,
    );
    expect(afterEmpty.cursor, 4);
    expect(afterEmpty.wrong, 0);
  });

  test('دمج الكلمات وتقسيمها', () {
    expect(
        matchRecitation(
                expectedNorm: const ['ولا', 'الضالين'],
                heardNorm: const ['و', 'لا', 'الضالين'],
                finalize: true)
            .correct,
        2);
    final merged = matchRecitation(
        expectedNorm: const ['و', 'لا', 'الضالين'],
        heardNorm: const ['ولا', 'الضالين'],
        finalize: true);
    expect(merged.correct, 3);
    expect(merged.extras, isEmpty);
  });

  test('آيات حقيقية بوقوف وهمزات ومد', () {
    const a = 'ذَٰلِكَ ٱلْكِتَٰبُ لَا رَيْبَ ۛ فِيهِ ۛ هُدًى لِّلْمُتَّقِينَ';
    expect(tokenizeAyah(a).length, 7);
    expect(_run(_exp(a), 'ذلك الكتاب لا ريب فيه هدى للمتقين').correct, 7);
    const b =
        'ٱلَّذِينَ يُؤْمِنُونَ بِٱلْغَيْبِ وَيُقِيمُونَ ٱلصَّلَوٰةَ وَمِمَّا رَزَقْنَٰهُمْ يُنفِقُونَ';
    final r =
        _run(_exp(b), 'الذين يؤمنون بالغيب ويقيمون الصلاة ومما رزقناهم ينفقون');
    expect(r.correct, r.total);
  });

  test(
      'درجات الصرامة: حذف حرف من «المستقيم» يمرّ في المتوسط ويُكشف في الصارم والحرفي',
      () {
    final exp = _exp('ٱهْدِنَا ٱلصِّرَٰطَ ٱلْمُسْتَقِيمَ');
    expect(_run(exp, 'اهدنا الصراط المستقم', s: Strictness.lenient).wrong, 0);
    expect(_run(exp, 'اهدنا الصراط المستقم', s: Strictness.normal).wrong, 0);
    expect(_run(exp, 'اهدنا الصراط المستقم', s: Strictness.strict).wrong, 1);
    expect(_run(exp, 'اهدنا الصراط المستقم', s: Strictness.literal).wrong, 1);
    // الرسم الإملائي المختلف لا يُعدّ خطأً حتى في الحرفي
    expect(
        _run(exp, 'اهدنا الصراط المستقيم', s: Strictness.literal).correct, 3);
    expect(
        _run(_exp('ذَٰلِكَ ٱلْكِتَٰبُ'), 'ذلك الكتاب', s: Strictness.literal)
            .correct,
        2);
  });

  test('الصرامة', () {
    final r = matchRecitation(
        expectedNorm: const ['الرحمن'],
        heardNorm: const ['الرحيم'],
        strictness: Strictness.strict,
        finalize: true);
    expect(r.wrong, 1);
  });
}
