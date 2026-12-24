import 'package:flutter_test/flutter_test.dart';
import 'package:riyaheen_aljinan/features/quran/core/ui/arabic_ordinals.dart';

void main() {
  test('الأعداد الترتيبية الأساسية', () {
    expect(arabicOrdinal(1), 'الأول');
    expect(arabicOrdinal(2), 'الثاني');
    expect(arabicOrdinal(10), 'العاشر');
  });

  test('من 11 إلى 19', () {
    expect(arabicOrdinal(11), 'الحادي عشر');
    expect(arabicOrdinal(12), 'الثاني عشر');
    expect(arabicOrdinal(19), 'التاسع عشر');
  });

  test('العشرات والمركّبات', () {
    expect(arabicOrdinal(20), 'العشرون');
    expect(arabicOrdinal(21), 'الحادي والعشرون');
    expect(arabicOrdinal(30), 'الثلاثون');
    expect(arabicOrdinal(45), 'الخامس والأربعون');
    expect(arabicOrdinal(60), 'الستون');
  });

  test('عناوين الجزء والحزب', () {
    expect(juzTitle(1), 'الجزء الأول');
    expect(hizbTitle(60), 'الحزب الستون');
  });

  test('خارج النطاق يرفع RangeError', () {
    expect(() => arabicOrdinal(0), throwsRangeError);
    expect(() => arabicOrdinal(100), throwsRangeError);
  });
}
