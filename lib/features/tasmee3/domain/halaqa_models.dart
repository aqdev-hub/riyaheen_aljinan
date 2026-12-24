import '../../quran/domain/entities/tafsir.dart' show AyahRef;
import '../../quran/domain/entities/tajweed_annotation.dart';
import 'recitation_matcher.dart';
import 'tasmee_grading.dart';
import 'word_tokenizer.dart';

/// تلقين: الشيخ يتلو الآية وتكرّرها بعده حتى تثبت، ثم ربط النطاق من الحفظ.
/// تسميع: تتلو من حفظك والمعلّم يسمع ويقدّر.
enum HalaqaMode { talqeen, tasmee }

enum HalaqaPhase { preparing, ready, sheikhReciting, listening, hesitating, feedback, finished, error }

class HalaqaConfig {
  final HalaqaMode mode;
  final AyahRef from;
  final AyahRef to;

  /// إظهار نص الآيات أثناء التسميع (افتراضيًا مخفي: تسميع من الحفظ)
  final bool showText;
  const HalaqaConfig({required this.mode, required this.from, required this.to, this.showText = false});
}

class HalaqaAyah {
  final int surah;
  final int ayah;
  final String text;
  final List<AyahWord> words;
  final List<TajweedAnnotation> tajweed;

  /// فهرس أول كلمة من هذه الآية ضمن كلمات النطاق كله
  final int offset;

  const HalaqaAyah({
    required this.surah,
    required this.ayah,
    required this.text,
    required this.words,
    required this.tajweed,
    required this.offset,
  });
}

/// الآية التي تقع فيها الكلمة العامة [wordIndex] (الأخيرة إن تجاوزت)
int ayahIndexForWord(List<HalaqaAyah> ayahs, int wordIndex) {
  for (var i = 0; i < ayahs.length; i++) {
    if (wordIndex < ayahs[i].offset + ayahs[i].words.length) return i;
  }
  return ayahs.isEmpty ? 0 : ayahs.length - 1;
}

class HalaqaReport {
  final HalaqaConfig config;
  final List<HalaqaAyah> ayahs;
  final MatchResult match;
  final List<AyahScore> scores;
  final double percent;
  final TasmeeGrade grade;
  final int hints;

  /// الكلمة العامة ← أسماء أحكام التجويد في الكلمات الخاطئة/الناقصة (من بيانات التجويد)
  final Map<int, List<String>> tajweedNotes;
  final bool fromTalqeen;

  /// الآية (فهرس) ← عدد مرات قاطعها المعلّم لتصحيح خطأ
  final Map<int, int> corrections;

  const HalaqaReport({
    required this.config,
    required this.ayahs,
    required this.match,
    required this.scores,
    required this.percent,
    required this.grade,
    required this.hints,
    required this.tajweedNotes,
    required this.fromTalqeen,
    this.corrections = const {},
  });

  int get totalCorrections => corrections.values.fold(0, (a, b) => a + b);

  List<WordResult> wordsOf(int ayahIndex) {
    final a = ayahs[ayahIndex];
    return match.words.sublist(a.offset, a.offset + a.words.length);
  }

  List<ExtraWord> extrasOf(int ayahIndex) {
    final a = ayahs[ayahIndex];
    final lo = ayahIndex == 0 ? -1 : a.offset;
    return [
      for (final e in match.extras)
        if (e.afterIndex >= lo && e.afterIndex < a.offset + a.words.length) e,
    ];
  }

  /// فهارس الآيات الأضعف من [threshold]%
  List<int> weakAyahs([double threshold = 90]) => [
        for (var i = 0; i < scores.length; i++)
          if (scores[i].percent < threshold) i,
      ];
}

/// يبني التقرير النهائي من مطابقة كاملة (finalize) لكل كلمات النطاق.
/// [prompted]: فهارس الآيات التي لقّنها المعلّم. [ruleLabel]: اسم عرض الحكم.
HalaqaReport buildHalaqaReport({
  required HalaqaConfig config,
  required List<HalaqaAyah> ayahs,
  required MatchResult match,
  required int hints,
  required Set<int> prompted,
  required String Function(String rule) ruleLabel,
  required bool fromTalqeen,
  Map<int, int> corrections = const {},
}) {
  final scores = <AyahScore>[];
  final notes = <int, List<String>>{};
  for (var i = 0; i < ayahs.length; i++) {
    final a = ayahs[i];
    final slice = match.words.sublist(a.offset, a.offset + a.words.length);
    final lo = i == 0 ? -1 : a.offset;
    final extras = match.extras.where((e) => e.afterIndex >= lo && e.afterIndex < a.offset + a.words.length).length;
    scores.add(AyahScore(
      surah: a.surah,
      ayah: a.ayah,
      total: slice.length,
      correct: slice.where((w) => w.status == WordStatus.correct).length,
      wrong: slice.where((w) => w.status == WordStatus.wrong).length,
      missing: slice.where((w) => w.status == WordStatus.missing).length,
      extras: extras,
      prompted: prompted.contains(i),
      corrections: corrections[i] ?? 0,
    ));
    for (var k = 0; k < slice.length; k++) {
      final st = slice[k].status;
      if (st != WordStatus.wrong && st != WordStatus.missing) continue;
      final w = a.words[k];
      final rules = <String>{};
      for (final t in a.tajweed) {
        if (t.end > w.start && t.start < w.end) rules.add(ruleLabel(t.rule));
      }
      if (rules.isNotEmpty) notes[a.offset + k] = rules.toList();
    }
  }
  final percent = overallPercent(scores);
  return HalaqaReport(
    config: config,
    ayahs: ayahs,
    match: match,
    scores: scores,
    percent: percent,
    grade: gradeFor(percent),
    hints: hints,
    tajweedNotes: notes,
    fromTalqeen: fromTalqeen,
    corrections: corrections,
  );
}

/// حالة شاشة الحلقة (ثابتة؛ المتحكم يبدّلها)
class HalaqaState {
  final HalaqaMode mode;
  final HalaqaPhase phase;
  final List<HalaqaAyah> ayahs;

  /// الآية الجارية (فهرس)
  final int current;

  /// نتيجة المطابقة الحية (نطاقها آية واحدة في التلقين، والنطاق كله في التسميع/الربط)
  final MatchResult? match;
  final int successes;
  final int target;
  final int attempt;
  final bool textVisible;

  /// مرحلة الربط في نهاية التلقين
  final bool binding;
  final String message;
  final String? error;
  final int hints;

  /// عدد مرات قاطعك المعلّم لتصحيح خطأ في هذه الجلسة
  final int corrections;
  final HalaqaReport? report;

  /// آخر نص سمعه المتعرّف (للعرض والتشخيص)
  final String heard;
  final bool phonemeTracking;

  const HalaqaState({
    this.mode = HalaqaMode.tasmee,
    this.phase = HalaqaPhase.preparing,
    this.ayahs = const [],
    this.current = 0,
    this.match,
    this.successes = 0,
    this.target = 3,
    this.attempt = 0,
    this.textVisible = false,
    this.binding = false,
    this.message = '',
    this.error,
    this.hints = 0,
    this.corrections = 0,
    this.report,
    this.heard = '',
    this.phonemeTracking = false,
  });

  HalaqaState copyWith({
    HalaqaMode? mode,
    HalaqaPhase? phase,
    List<HalaqaAyah>? ayahs,
    int? current,
    MatchResult? match,
    bool clearMatch = false,
    int? successes,
    int? target,
    int? attempt,
    bool? textVisible,
    bool? binding,
    String? message,
    String? error,
    int? hints,
    int? corrections,
    HalaqaReport? report,
    String? heard,
    bool? phonemeTracking,
  }) {
    return HalaqaState(
      mode: mode ?? this.mode,
      phase: phase ?? this.phase,
      ayahs: ayahs ?? this.ayahs,
      current: current ?? this.current,
      match: clearMatch ? null : (match ?? this.match),
      successes: successes ?? this.successes,
      target: target ?? this.target,
      attempt: attempt ?? this.attempt,
      textVisible: textVisible ?? this.textVisible,
      binding: binding ?? this.binding,
      message: message ?? this.message,
      error: error ?? this.error,
      hints: hints ?? this.hints,
      corrections: corrections ?? this.corrections,
      report: report ?? this.report,
      heard: heard ?? this.heard,
      phonemeTracking: phonemeTracking ?? this.phonemeTracking,
    );
  }

  /// تسميع كامل النطاق (تسميع أو ربط بعد التلقين)
  bool get wholeRange => mode == HalaqaMode.tasmee || binding;
}
