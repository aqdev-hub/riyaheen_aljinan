import '../entities/asbab_nuzul.dart';
import '../entities/ayah.dart';
import '../entities/mushaf_line.dart';
import '../entities/quarter_marker.dart';
import '../entities/surah.dart';
import '../entities/tafsir.dart';
import '../entities/tajweed_annotation.dart';
import '../entities/word_meaning.dart';

/// العقد المجرّد لمستودع بيانات القرآن — لا يعرف كيف تُخزَّن البيانات فعليًا
/// (SQLite حاليًا)، فقط "ما الذي يمكن طلبه" من طبقة العرض. يُحقن عبر
/// Riverpod (quranRepositoryProvider) بدل أي Singleton ساكن.
abstract class QuranRepository {
  /// إجمالي عدد صفحات المصحف المطبوع (604 صفحة، تخطيط مصحف المدينة)
  int get totalPages;

  Future<List<Surah>> getSurahList();
  Future<Surah?> getSurahByNumber(int number);

  Future<List<Ayah>> getAyahsForSurah(int surahNumber);
  Future<Ayah?> getAyah(int surahNumber, int ayahNumber);
  /// بحث في نص القرآن؛ [surahNumber] يحصر البحث في سورة واحدة
  Future<List<Ayah>> searchInQuran(String query, {int? surahNumber});

  Future<Tafsir?> getTafsir({
    required int surah,
    required int ayah,
    required TafsirType type,
  });

  /// تفسير كل آيات سورة (بالترتيب) من مصدر معيّن — استعلام واحد للسورة كاملة
  Future<List<Tafsir>> getTafsirForSurah(int surah, TafsirType type);

  /// أنواع التفسير المتوفرة فعليًا في القاعدة (البغوي اختياري)
  Future<List<TafsirType>> getAvailableTafsirTypes();

  Future<List<WordMeaning>> getWordMeanings({required int surah, required int ayah});
  Future<bool> hasWordMeanings(int surah, int ayah);

  Future<List<TajweedAnnotation>> getTajweedAnnotations(int surah, int ayah);

  /// سبب نزول آية معيّنة (أو null إن لم يُذكر لها سبب في المصدر)
  Future<AsbabNuzul?> getAsbabNuzul(int surah, int ayah);

  /// أرقام صفحات بداية كل جزء (30 عنصرًا) لفهرس الأجزاء
  Future<List<int>> getJuzStartPages();

  /// مواضع بداية الأجزاء الثلاثين كمراجع آيات (من جدول juz_starts أو الاحتياطي)
  Future<List<AyahRef>> getJuzStartRefs();

  /// أرباع الأحزاب الـ240 مرتبة، بصفحتي البداية والنهاية لكل ربع. قائمة فارغة
  /// إن لم تُضمَّن بيانات الأرباع في القاعدة (فلا يُخترع أي موضع).
  Future<List<QuarterMarker>> getQuarterMarkers();

  /// رقم الجزء (1..30) الذي تقع فيه آية
  Future<int> getJuzNumber(int surah, int ayah);

  /// رقم ربع الحزب (1..240) أو null إن لم تُضمَّن بيانات الأرباع في القاعدة
  Future<int?> getQuarterIndex(int surah, int ayah);

  Future<bool> hasQuarterData();

  /// عدد كلمات كل آية في سورة معيّنة (مطلوب لمعرفة هل نطاق كلمات على سطر
  /// معيّن يغطي الآية كاملة أم جزءًا منها فقط عند حدود الصفحة)
  Future<Map<int, int>> getWordCountsForSurah(int surah);

  /// محتوى صفحة مصحفية كاملة برقمها (1 إلى 604)
  Future<MushafPageContent> getMushafPage(int pageNumber);

  /// كل الآيات التي *تبدأ* فعليًا في هذه الصفحة (لا التي تمتد إليها من
  /// صفحة سابقة) — لعرض قراءة متصلة (تفسير/معاني/سبب نزول) صفحة بصفحة
  /// بنفس ترقيم صفحات المصحف الـ604 دون تكرار أي آية في صفحتين
  Future<List<Ayah>> getAyahsStartingOnPage(int pageNumber);

  /// رقم الصفحة المصحفية التي تبدأ فيها آية معيّنة
  Future<int> getPageNumberForAyah(int surah, int ayah);
}
