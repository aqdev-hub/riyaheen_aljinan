import 'recitation_matcher.dart';

/// Builds the live word view from the acoustic cursor and confirmed issues.
/// Words after the cursor remain pending until the session is finalized.
MatchResult matchPronunciation({
  required int length,
  required int cursor,
  required Map<int, WordStatus> issues,
  bool finalize = false,
}) {
  final reached = cursor.clamp(0, length).toInt();
  return MatchResult([
    for (var i = 0; i < length; i++)
      WordResult(issues[i] ??
          (i < reached
              ? WordStatus.correct
              : finalize
                  ? WordStatus.missing
                  : WordStatus.pending)),
  ], const [], reached);
}

/// منطق «النطاق الحي والمجمَّد» في التصحيح الفوري. حين يقاطعك المعلّم عند خطأ
/// في آية، يُجمَّد ما قبل الآية بنتيجته ويبدأ النطاق الحي من أول الآية، وفي
/// النهاية تُدمج النتيجتان بفهارس عامة على كل كلمات النطاق.

/// يضم النتيجة الحية [live] (فهارسها نسبة إلى [scopeStart]) إلى المجمَّد
MatchResult mergeScope({
  required List<WordResult> frozen,
  required List<ExtraWord> frozenExtras,
  required MatchResult live,
  required int scopeStart,
}) {
  return MatchResult(
    [...frozen, ...live.words],
    [
      ...frozenExtras,
      for (final e in live.extras) ExtraWord(e.afterIndex + scopeStart, e.heard)
    ],
    scopeStart + live.cursor,
  );
}

/// فهرس (في النطاق الحي) أول كلمة خاطئة/ناقصة يؤكدها سياق كلمتين تاليتين
/// صحيحتين. في الإسقاط المتصل (مثل تخطي آية) يؤكد نهاية الإسقاط هذا السياق.
/// [skip] يستثني آيات استنفدت حدّ مرات التصحيح. null إن لم يوجد.
int? firstConfirmedMistake(MatchResult m,
    {bool Function(int liveIndex)? skip}) {
  for (var i = 0; i < m.words.length; i++) {
    final st = m.words[i].status;
    if (st != WordStatus.wrong && st != WordStatus.missing) continue;
    if (skip != null && skip(i)) continue;

    if (st == WordStatus.wrong) {
      if (i + 2 >= m.words.length || m.cursor < i + 3) continue;
      if (m.words[i + 1].status == WordStatus.correct &&
          m.words[i + 2].status == WordStatus.correct) {
        return i;
      }
      continue;
    }

    // Confirm a skipped word or ayah only after two later words align.
    var end = i;
    while (end + 1 < m.words.length &&
        m.words[end + 1].status == WordStatus.missing) {
      end++;
    }
    if (end + 2 < m.words.length &&
        m.cursor >= end + 3 &&
        m.words[end + 1].status == WordStatus.correct &&
        m.words[end + 2].status == WordStatus.correct) {
      return i;
    }
  }
  return null;
}
