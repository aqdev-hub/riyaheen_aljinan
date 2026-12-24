/// الأعداد الترتيبية العربية (مذكّر) لعناوين الأجزاء (1–30) والأحزاب (1–60).
/// تُولَّد بقاعدة لغوية ثابتة لا بقائمة مكتوبة يدويًا، وتُختبر في
/// test/arabic_ordinals_test.dart.
library;

const List<String> _simple = [
  '', 'الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس', 'السابع', 'الثامن', 'التاسع', 'العاشر',
];

const List<String> _compound = [
  '', 'الحادي', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس', 'السابع', 'الثامن', 'التاسع',
];

const List<String> _tens = [
  '', '', 'العشرون', 'الثلاثون', 'الأربعون', 'الخمسون', 'الستون', 'السبعون', 'الثمانون', 'التسعون',
];

/// «الأول» … «التسعون». ترفع [RangeError] خارج 1..99.
String arabicOrdinal(int n) {
  if (n < 1 || n > 99) {
    throw RangeError.range(n, 1, 99, 'n');
  }
  if (n <= 10) return _simple[n];
  if (n <= 19) return '${_compound[n - 10]} عشر';
  final unit = n % 10;
  final tens = _tens[n ~/ 10];
  return unit == 0 ? tens : '${_compound[unit]} و$tens';
}

String juzTitle(int juz) => 'الجزء ${arabicOrdinal(juz)}';

String hizbTitle(int hizb) => 'الحزب ${arabicOrdinal(hizb)}';
