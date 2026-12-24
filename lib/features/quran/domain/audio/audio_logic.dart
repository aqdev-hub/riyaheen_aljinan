import '../entities/tafsir.dart' show AyahRef;

/// منطق صرف بلا اعتماد على Flutter ولا الشبكة (قابل للاختبار مباشرة).

/// اسم ملف الآية في everyayah.com: سورة ثلاثية الخانات + آية ثلاثية: 002255.mp3
String audioFileName(int surah, int ayah) =>
    '${surah.toString().padLeft(3, '0')}${ayah.toString().padLeft(3, '0')}.mp3';

String ayahAudioUrl(String folder, int surah, int ayah) =>
    'https://everyayah.com/data/$folder/${audioFileName(surah, ayah)}';

/// الآية التالية عبر حدود السور، أو null بعد آخر آية في المصحف.
/// [counts]: رقم السورة ← عدد آياتها.
AyahRef? nextAyahRef(AyahRef r, Map<int, int> counts) {
  final total = counts[r.surah];
  if (total == null) return null;
  if (r.ayah < total) return AyahRef(r.surah, r.ayah + 1);
  if (r.surah < 114) return AyahRef(r.surah + 1, 1);
  return null;
}

/// الآية السابقة عبر حدود السور، أو null قبل أول آية.
AyahRef? previousAyahRef(AyahRef r, Map<int, int> counts) {
  if (r.ayah > 1) return AyahRef(r.surah, r.ayah - 1);
  if (r.surah <= 1) return null;
  final previousTotal = counts[r.surah - 1];
  return previousTotal == null ? null : AyahRef(r.surah - 1, previousTotal);
}

/// كل الآيات من [from] إلى [to] شاملتين (فارغة إن كانت البداية بعد النهاية
/// أو كان النطاق غير صالح). حدّ أمان 6236 آية.
List<AyahRef> ayahRange(AyahRef from, AyahRef to, Map<int, int> counts) {
  if (from.compareTo(to) > 0) return const [];
  final result = <AyahRef>[];
  AyahRef? cur = from;
  while (cur != null && result.length < 6236) {
    result.add(cur);
    if (cur == to) break;
    cur = nextAyahRef(cur, counts);
  }
  return result;
}

int clampInt(int value, int min, int max) => value < min ? min : (value > max ? max : value);
