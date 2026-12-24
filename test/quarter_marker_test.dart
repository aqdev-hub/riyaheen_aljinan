import 'package:flutter_test/flutter_test.dart';
import 'package:riyaheen_aljinan/features/quran/domain/entities/quarter_marker.dart';

List<QuarterMarker> _markers() => [
      for (var i = 1; i <= 240; i++)
        QuarterMarker(index: i, surah: 1, ayah: 1, startPage: i, endPage: i),
    ];

void main() {
  test('اشتقاق الحزب والجزء وترتيب الربع من فهرس الربع', () {
    const first = QuarterMarker(index: 1, surah: 1, ayah: 1, startPage: 1, endPage: 4);
    expect((first.hizb, first.juz, first.quarterInHizb), (1, 1, 1));
    const q5 = QuarterMarker(index: 5, surah: 2, ayah: 75, startPage: 11, endPage: 14);
    expect((q5.hizb, q5.juz, q5.quarterInHizb), (2, 1, 1));
    const q9 = QuarterMarker(index: 9, surah: 2, ayah: 142, startPage: 22, endPage: 24);
    expect((q9.hizb, q9.juz, q9.quarterInHizb), (3, 2, 1));
    const last = QuarterMarker(index: 240, surah: 114, ayah: 1, startPage: 604, endPage: 604);
    expect((last.hizb, last.juz, last.quarterInHizb), (60, 30, 4));
  });

  test('التجميع الهرمي: 30 جزءًا × حزبان × 4 أرباع', () {
    final groups = groupQuarterMarkers(_markers());
    expect(groups.length, 30);
    expect(groups.every((j) => j.hizbs.length == 2), isTrue);
    expect(groups.expand((j) => j.hizbs).every((h) => h.quarters.length == 4), isTrue);
    expect(groups.first.juz, 1);
    expect(groups.last.hizbs.last.hizb, 60);
  });

  test('قائمة فارغة تعطي تجميعًا فارغًا', () {
    expect(groupQuarterMarkers(const []), isEmpty);
  });
}
