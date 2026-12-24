import 'tafsir.dart' show AyahRef;

/// موضع بداية ربع حزب (1..240) مع صفحتي بدايته ونهايته في مصحف المدينة.
/// كل القيم مأخوذة من جدول quarters وتخطيط الصفحات في قاعدة البيانات، لا من
/// أي نص ثابت. الحزب = ربعان×4، والجزء = حزبان.
class QuarterMarker {
  final int index;
  final int surah;
  final int ayah;
  final int startPage;
  final int endPage;

  const QuarterMarker({
    required this.index,
    required this.surah,
    required this.ayah,
    required this.startPage,
    required this.endPage,
  });

  AyahRef get ref => AyahRef(surah, ayah);
  int get hizb => ((index - 1) ~/ 4) + 1;
  int get juz => ((hizb - 1) ~/ 2) + 1;

  /// ترتيب الربع داخل حزبه (1..4)
  int get quarterInHizb => ((index - 1) % 4) + 1;
}

class HizbGroup {
  final int hizb;
  final List<QuarterMarker> quarters;
  const HizbGroup(this.hizb, this.quarters);
}

class JuzGroup {
  final int juz;
  final List<HizbGroup> hizbs;
  const JuzGroup(this.juz, this.hizbs);
}

/// يجمع الأرباع (مرتبة بالفهرس) هرميًا: جزء ← حزب ← أرباع
List<JuzGroup> groupQuarterMarkers(List<QuarterMarker> markers) {
  final juzs = <JuzGroup>[];
  for (final m in markers) {
    if (juzs.isEmpty || juzs.last.juz != m.juz) {
      juzs.add(JuzGroup(m.juz, <HizbGroup>[]));
    }
    final hizbs = juzs.last.hizbs;
    if (hizbs.isEmpty || hizbs.last.hizb != m.hizb) {
      hizbs.add(HizbGroup(m.hizb, <QuarterMarker>[]));
    }
    hizbs.last.quarters.add(m);
  }
  return juzs;
}
