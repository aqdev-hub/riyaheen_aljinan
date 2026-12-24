import 'recitation_matcher.dart';

/// تقدير الحفظ بعد التسميع. الدرجة من 100 مبنية على الكلمات الصحيحة، مع خصم
/// للكلمات الزائدة ولكل مرة لقّنك فيها المعلّم.
enum TasmeeGrade { excellent, veryGood, good, acceptable, repeat }

extension TasmeeGradeText on TasmeeGrade {
  String get label {
    switch (this) {
      case TasmeeGrade.excellent:
        return 'ممتاز';
      case TasmeeGrade.veryGood:
        return 'جيد جدًا';
      case TasmeeGrade.good:
        return 'جيد';
      case TasmeeGrade.acceptable:
        return 'مقبول';
      case TasmeeGrade.repeat:
        return 'يحتاج إلى إعادة';
    }
  }

  /// كلمة المعلّم بعد التقدير (نص من التطبيق، لا اقتباس عن أحد)
  String get comment {
    switch (this) {
      case TasmeeGrade.excellent:
        return 'ما شاء الله، حفظ متقن. ثبّته بمراجعة قريبة.';
      case TasmeeGrade.veryGood:
        return 'أحسنت، حفظ جيد جدًا مع هنات يسيرة؛ راجع المواضع الملوّنة.';
      case TasmeeGrade.good:
        return 'حفظ جيد لكنه يحتاج تثبيتًا؛ أعد الآيات الضعيفة ثم سمّع من جديد.';
      case TasmeeGrade.acceptable:
        return 'الحفظ مقبول وغير ثابت بعد؛ لقّن نفسك الآيات الضعيفة قبل التسميع القادم.';
      case TasmeeGrade.repeat:
        return 'لم يثبت الحفظ بعد؛ ابدأ بالتلقين وكرّر الآية مع الشيخ ثم سمّع.';
    }
  }
}

TasmeeGrade gradeFor(double percent) {
  if (percent >= 97) return TasmeeGrade.excellent;
  if (percent >= 90) return TasmeeGrade.veryGood;
  if (percent >= 80) return TasmeeGrade.good;
  if (percent >= 65) return TasmeeGrade.acceptable;
  return TasmeeGrade.repeat;
}

/// درجة آية واحدة
class AyahScore {
  final int surah;
  final int ayah;
  final int total;
  final int correct;
  final int wrong;
  final int missing;
  final int extras;
  final bool prompted; // لقّنه المعلّم في هذه الآية

  /// عدد مرات قاطعه المعلّم في هذه الآية لتصحيح خطأ (كل مرة تخصم 4)
  final int corrections;

  const AyahScore({
    required this.surah,
    required this.ayah,
    required this.total,
    required this.correct,
    required this.wrong,
    required this.missing,
    required this.extras,
    required this.prompted,
    this.corrections = 0,
  });

  double get percent {
    if (total == 0) return 0;
    final p = correct / total * 100 - extras * 1.5 - (prompted ? 3 : 0) - corrections * 4;
    return p < 0 ? 0 : (p > 100 ? 100 : p);
  }

  bool get perfect => correct == total && extras == 0;

  /// درجة آية من نتيجة مطابقة محصورة في كلمات الآية
  factory AyahScore.fromMatch(int surah, int ayah, MatchResult m, {bool prompted = false, int corrections = 0}) {
    return AyahScore(
      surah: surah,
      ayah: ayah,
      total: m.total,
      correct: m.correct,
      wrong: m.wrong,
      missing: m.missing,
      extras: m.extras.length,
      prompted: prompted,
      corrections: corrections,
    );
  }
}

/// الدرجة الكلية: متوسط مرجَّح بعدد كلمات كل آية
double overallPercent(List<AyahScore> scores) {
  var words = 0;
  var weighted = 0.0;
  for (final s in scores) {
    words += s.total;
    weighted += s.percent * s.total;
  }
  return words == 0 ? 0 : weighted / words;
}
