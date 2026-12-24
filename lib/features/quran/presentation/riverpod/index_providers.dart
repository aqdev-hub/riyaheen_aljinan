import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/ayah.dart';
import '../../domain/entities/quarter_marker.dart';
import '../../domain/entities/tafsir.dart' show AyahRef;
import 'quran_providers.dart';

/// بيانات شاشة الفهرس (السور والأجزاء/الأحزاب). مزودات قراءة فقط تُخزَّن
/// مؤقتًا تلقائيًا؛ كل القيم من المستودع لا من نصوص ثابتة.

/// 240 ربع حزب بصفحاتها (فارغة إن لم تُضمَّن بيانات الأرباع في القاعدة)
final quarterMarkersProvider = FutureProvider<List<QuarterMarker>>((ref) {
  return ref.watch(quranRepositoryProvider).getQuarterMarkers();
});

/// مواضع بدايات الأجزاء الثلاثين (للعرض الاحتياطي حين تغيب بيانات الأرباع)
final juzStartRefsProvider = FutureProvider<List<AyahRef>>((ref) {
  return ref.watch(quranRepositoryProvider).getJuzStartRefs();
});

/// آية واحدة بنصها (لعرض مطلع كل ربع في بطاقته)
final quranAyahProvider = FutureProvider.family<Ayah?, AyahRef>((ref, aref) {
  return ref.watch(quranRepositoryProvider).getAyah(aref.surah, aref.ayah);
});
