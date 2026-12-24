import 'dart:convert';

import '../../core/arabic_search.dart';
import '../../domain/entities/asbab_nuzul.dart';
import '../../domain/entities/ayah.dart';
import '../../domain/entities/mushaf_line.dart';
import '../../domain/entities/quarter_marker.dart';
import '../../domain/entities/surah.dart';
import '../../domain/entities/tafsir.dart';
import '../../domain/entities/tajweed_annotation.dart';
import '../../domain/entities/word_meaning.dart';
import '../../domain/repositories/quran_repository.dart';
import '../datasources/quran_local_data_source.dart';

/// التنفيذ الفعلي لمستودع القرآن: يحوّل صفوف SQLite الخام إلى كيانات Domain،
/// ويطبّق منطق العمل (تطبيع البحث العربي، التخزين المؤقت في الذاكرة).
class QuranRepositoryImpl implements QuranRepository {
  final QuranLocalDataSource _ds;
  QuranRepositoryImpl(this._ds);

  @override
  final int totalPages = 604;

  // ===== تخزين مؤقت بسيط في الذاكرة =====
  List<Surah>? _surahCache;
  final Map<int, List<Ayah>> _ayahsBySurahCache = {};
  final Map<String, Ayah> _ayahCache = {}; // key: "surah:ayah"
  final Map<int, Map<int, int>> _wordCountCache = {};
  List<Map<String, dynamic>>? _allAyahRowsCache;

  @override
  Future<List<Surah>> getSurahList() async {
    if (_surahCache != null) return _surahCache!;
    final rows = await _ds.getAllSurahRows();
    _surahCache = rows.map(Surah.fromMap).toList();
    return _surahCache!;
  }

  @override
  Future<Surah?> getSurahByNumber(int number) async {
    final list = await getSurahList();
    for (final s in list) {
      if (s.number == number) return s;
    }
    return null;
  }

  @override
  Future<List<Ayah>> getAyahsForSurah(int surahNumber) async {
    if (_ayahsBySurahCache.containsKey(surahNumber)) {
      return _ayahsBySurahCache[surahNumber]!;
    }
    final rows = await _ds.getAyahRowsForSurah(surahNumber);
    final result = <Ayah>[];
    for (final row in rows) {
      result.add(await _buildAyah(row));
    }
    _ayahsBySurahCache[surahNumber] = result;
    return result;
  }

  @override
  Future<Ayah?> getAyah(int surahNumber, int ayahNumber) async {
    final key = '$surahNumber:$ayahNumber';
    if (_ayahCache.containsKey(key)) return _ayahCache[key];
    final row = await _ds.getAyahRow(surahNumber, ayahNumber);
    if (row == null) return null;
    return _buildAyah(row);
  }

  Future<Ayah> _buildAyah(Map<String, dynamic> row) async {
    final surah = row['surah'] as int;
    final ayahNum = row['ayah'] as int;
    final key = '$surah:$ayahNum';
    final cached = _ayahCache[key];
    if (cached != null) return cached;

    final tajweedRaw = await _ds.getTajweedAnnotationsRaw(surah, ayahNum);
    var annotations = const <TajweedAnnotation>[];
    if (tajweedRaw != null && tajweedRaw.isNotEmpty) {
      final list = jsonDecode(tajweedRaw) as List<dynamic>;
      annotations = list.map((e) => TajweedAnnotation.fromMap(e as Map<String, dynamic>)).toList();
    }

    final ayah = Ayah(surah: surah, ayah: ayahNum, text: row['text'] as String, tajweed: annotations);
    _ayahCache[key] = ayah;
    return ayah;
  }

  @override
  Future<List<Ayah>> searchInQuran(String query, {int? surahNumber}) async {
    if (query.trim().isEmpty) return const [];

    _allAyahRowsCache ??= await _ds.getAllAyahRows();
    final normalizedQuery = _normalizeArabic(query);
    final results = <Ayah>[];

    for (final row in _allAyahRowsCache!) {
      if (surahNumber != null && row['surah'] != surahNumber) continue;
      final normalizedText = _normalizeArabic(row['text'] as String);
      if (normalizedText.contains(normalizedQuery)) {
        results.add(await _buildAyah(row));
      }
    }

    results.sort((a, b) {
      if (a.surah != b.surah) return a.surah.compareTo(b.surah);
      return a.ayah.compareTo(b.ayah);
    });

    return results;
  }

  /// تطبيع النص العربي للبحث (إزالة التشكيل وتوحيد الألف والهمزات)
  String _normalizeArabic(String input) => normalizeArabicForSearch(input);

  // ---------- التفسير ----------
  Tafsir _tafsirFromRow(Map<String, dynamic> row, TafsirType type, String resolvedText) {
    final surah = row['surah'] as int;
    final ayah = row['ayah'] as int;
    return Tafsir(
      surah: surah,
      ayah: ayah,
      type: type,
      text: resolvedText,
      rangeStart: AyahRef.parse(row['range_start'] as String),
      rangeEnd: AyahRef.parse(row['range_end'] as String),
      isLead: AyahRef.parse(row['lead'] as String) == AyahRef(surah, ayah),
    );
  }

  @override
  Future<Tafsir?> getTafsir({
    required int surah,
    required int ayah,
    required TafsirType type,
  }) async {
    final row = await _ds.getTafsirRow(surah, ayah, type.dbKey);
    if (row == null) return null;
    var text = row['text'] as String;
    if (text.isEmpty) {
      // آية تابعة لمجموعة: النص مخزَّن في صف رأس المجموعة
      final lead = AyahRef.parse(row['lead'] as String);
      final leadRow = await _ds.getTafsirRow(lead.surah, lead.ayah, type.dbKey);
      text = (leadRow?['text'] as String?) ?? '';
    }
    return _tafsirFromRow(row, type, text);
  }

  @override
  Future<List<Tafsir>> getTafsirForSurah(int surah, TafsirType type) async {
    final rows = await _ds.getTafsirRowsForSurah(surah, type.dbKey);
    final byAyah = {for (final r in rows) r['ayah'] as int: r};
    final result = <Tafsir>[];
    for (final row in rows) {
      var text = row['text'] as String;
      if (text.isEmpty) {
        final lead = AyahRef.parse(row['lead'] as String);
        if (lead.surah == surah && byAyah[lead.ayah] != null) {
          text = byAyah[lead.ayah]!['text'] as String;
        } else {
          final leadRow = await _ds.getTafsirRow(lead.surah, lead.ayah, type.dbKey);
          text = (leadRow?['text'] as String?) ?? '';
        }
      }
      result.add(_tafsirFromRow(row, type, text));
    }
    return result;
  }

  List<TafsirType>? _availableTafsirCache;

  @override
  Future<List<TafsirType>> getAvailableTafsirTypes() async {
    if (_availableTafsirCache != null) return _availableTafsirCache!;
    final info = await _ds.getBuildInfo();
    final keys = (info['tafsir_types'] ?? 'muyassar,ibn_kathir').split(',');
    _availableTafsirCache = [
      for (final t in TafsirType.values)
        if (keys.contains(t.dbKey)) t,
    ];
    return _availableTafsirCache!;
  }

  @override
  Future<List<WordMeaning>> getWordMeanings({required int surah, required int ayah}) async {
    final rows = await _ds.getWordMeaningRows(surah, ayah);
    return rows
        .map((r) => WordMeaning(
              surah: r['surah'] as int,
              ayah: r['ayah'] as int,
              word: r['word'] as String,
              meaning: r['meaning'] as String,
            ))
        .toList();
  }

  @override
  Future<bool> hasWordMeanings(int surah, int ayah) async {
    final list = await getWordMeanings(surah: surah, ayah: ayah);
    return list.isNotEmpty;
  }

  @override
  Future<List<TajweedAnnotation>> getTajweedAnnotations(int surah, int ayah) async {
    final ayahObj = await getAyah(surah, ayah);
    return ayahObj?.tajweed ?? const [];
  }

  @override
  Future<AsbabNuzul?> getAsbabNuzul(int surah, int ayah) async {
    var row = await _ds.getAsbabNuzulRow(surah, ayah);

    if (row == null) {
      // قد تشمل رواية واحدة عدة آيات: حقل covers_ayahs يحمل أرقام الآيات
      // العامة (1..6236) وليس رقمها داخل السورة، فنحوّل رقم الآية لرقم عام
      final surahs = await getSurahList();
      var globalId = ayah;
      for (final s in surahs) {
        if (s.number >= surah) break;
        globalId += s.ayahCount;
      }
      final rows = await _ds.getAsbabNuzulRowsForSurah(surah);
      for (final r in rows) {
        final covers = ((r['covers_ayahs'] as String?) ?? '')
            .split(',')
            .map((e) => int.tryParse(e.trim()))
            .whereType<int>();
        if (covers.contains(globalId)) {
          row = r;
          break;
        }
      }
    }

    if (row == null) return null;
    return AsbabNuzul(
      surah: surah,
      ayah: ayah,
      text: row['text'] as String,
    );
  }

  @override
  Future<List<Ayah>> getAyahsStartingOnPage(int pageNumber) async {
    final content = await getMushafPage(pageNumber);
    final minWordPos = <String, int>{};
    final order = <String>[];
    for (final line in content.lines) {
      for (final w in line.words) {
        final key = '${w.surah}:${w.ayah}';
        if (!minWordPos.containsKey(key)) {
          order.add(key);
          minWordPos[key] = w.wordPosition;
        } else if (w.wordPosition < minWordPos[key]!) {
          minWordPos[key] = w.wordPosition;
        }
      }
    }

    final result = <Ayah>[];
    for (final key in order) {
      if (minWordPos[key] != 1) continue; // لا تبدأ هنا فعليًا، امتداد من صفحة سابقة
      final parts = key.split(':');
      final ayah = await getAyah(int.parse(parts[0]), int.parse(parts[1]));
      if (ayah != null) result.add(ayah);
    }
    return result;
  }

  // ---------- الأجزاء والأرباع ----------
  // احتياطي لقاعدة بلا جدول juz_starts. (تصحيح: الجزء 4 يبدأ 3:93 لا 3:92؛
  // تحقّقتُ من القائمة مقابل علامات ۞ في النص عند بناء القاعدة)
  static const List<(int, int)> _fallbackJuzStarts = [
    (1, 1), (2, 142), (2, 253), (3, 93), (4, 24), (4, 148), (5, 82), (6, 111),
    (7, 88), (8, 41), (9, 93), (11, 6), (12, 53), (15, 1), (17, 1), (18, 75),
    (21, 1), (23, 1), (25, 21), (27, 56), (29, 46), (33, 31), (36, 28), (39, 32),
    (41, 47), (46, 1), (51, 31), (58, 1), (67, 1), (78, 1),
  ];
  List<AyahRef>? _juzStartsCache;
  List<AyahRef>? _quartersCache;
  List<int>? _juzPagesCache;
  List<QuarterMarker>? _quarterMarkersCache;

  Future<List<AyahRef>> _juzStarts() async {
    if (_juzStartsCache != null) return _juzStartsCache!;
    final rows = await _ds.getJuzStartRows();
    _juzStartsCache = rows.length == 30
        ? [for (final r in rows) AyahRef(r['surah'] as int, r['ayah'] as int)]
        : [for (final (s, a) in _fallbackJuzStarts) AyahRef(s, a)];
    return _juzStartsCache!;
  }

  Future<List<AyahRef>> _quarters() async {
    if (_quartersCache != null) return _quartersCache!;
    final rows = await _ds.getQuarterRows();
    _quartersCache = [for (final r in rows) AyahRef(r['surah'] as int, r['ayah'] as int)];
    return _quartersCache!;
  }

  /// فهرس (مبني على 1) لآخر عنصر في قائمة مرتبة لا يتجاوز [pos]؛ 0 إن لم يوجد
  int _positionIn(List<AyahRef> starts, AyahRef pos) {
    var index = 0;
    for (var i = 0; i < starts.length; i++) {
      if (starts[i].compareTo(pos) <= 0) {
        index = i + 1;
      } else {
        break;
      }
    }
    return index;
  }

  @override
  Future<List<int>> getJuzStartPages() async {
    if (_juzPagesCache != null) return _juzPagesCache!;
    final pages = <int>[];
    for (final ref in await _juzStarts()) {
      pages.add(await getPageNumberForAyah(ref.surah, ref.ayah));
    }
    _juzPagesCache = pages;
    return pages;
  }

  @override
  Future<List<AyahRef>> getJuzStartRefs() => _juzStarts();

  @override
  Future<List<QuarterMarker>> getQuarterMarkers() async {
    final cached = _quarterMarkersCache;
    if (cached != null) return cached;

    final quarters = await _quarters();
    if (quarters.length != 240) return const [];

    final surahs = await getSurahList();
    final ayahCounts = {for (final s in surahs) s.number: s.ayahCount};
    final markers = <QuarterMarker>[];
    for (var i = 0; i < quarters.length; i++) {
      final start = quarters[i];
      final startPage = await getPageNumberForAyah(start.surah, start.ayah);
      var endPage = totalPages;
      if (i + 1 < quarters.length) {
        // نهاية الربع = صفحة آخر كلمة في الآية التي تسبق بداية الربع التالي
        final last = _ayahBefore(quarters[i + 1], ayahCounts);
        endPage = last == null ? startPage : await _lastPageOfAyah(last);
      }
      markers.add(QuarterMarker(
        index: i + 1,
        surah: start.surah,
        ayah: start.ayah,
        startPage: startPage,
        endPage: endPage < startPage ? startPage : endPage,
      ));
    }
    _quarterMarkersCache = markers;
    return markers;
  }

  /// الآية التي تسبق [ref] مباشرة (عبر حدود السور)، أو null قبل أول آية
  AyahRef? _ayahBefore(AyahRef ref, Map<int, int> ayahCounts) {
    if (ref.ayah > 1) return AyahRef(ref.surah, ref.ayah - 1);
    if (ref.surah <= 1) return null;
    final previousCount = ayahCounts[ref.surah - 1];
    return previousCount == null ? null : AyahRef(ref.surah - 1, previousCount);
  }

  /// صفحة آخر موضع في الآية (آخر موضع في ملف المصحف هو رمز نهاية الآية)؛
  /// وعند غياب بيانات الكلمات نرجع لصفحة بداية الآية بدل التخمين.
  Future<int> _lastPageOfAyah(AyahRef ref) async {
    final counts = await getWordCountsForSurah(ref.surah);
    final wordCount = counts[ref.ayah];
    if (wordCount != null) {
      final row = await _ds.getWordIndexRow(ref.surah, ref.ayah, wordCount);
      if (row != null) {
        final page = await _ds.getPageNumberForWordId(row['word_id'] as int);
        if (page != null) return page;
      }
    }
    return getPageNumberForAyah(ref.surah, ref.ayah);
  }

  @override
  Future<int> getJuzNumber(int surah, int ayah) async {
    final n = _positionIn(await _juzStarts(), AyahRef(surah, ayah));
    return n == 0 ? 1 : n;
  }

  @override
  Future<bool> hasQuarterData() async => (await _quarters()).length == 240;

  @override
  Future<int?> getQuarterIndex(int surah, int ayah) async {
    final quarters = await _quarters();
    if (quarters.length != 240) return null;
    final n = _positionIn(quarters, AyahRef(surah, ayah));
    return n == 0 ? 1 : n;
  }

  @override
  Future<Map<int, int>> getWordCountsForSurah(int surah) async {
    if (_wordCountCache.containsKey(surah)) return _wordCountCache[surah]!;
    final rows = await _ds.getWordCountRowsForSurah(surah);
    final map = <int, int>{
      for (final r in rows) (r['ayah'] as int): (r['word_count'] as int),
    };
    _wordCountCache[surah] = map;
    return map;
  }

  final Map<String, int> _ayahPageCache = {};

  @override
  Future<int> getPageNumberForAyah(int surah, int ayah) async {
    final key = '$surah:$ayah';
    final cached = _ayahPageCache[key];
    if (cached != null) return cached;
    final wordRow = await _ds.getWordIndexRow(surah, ayah, 1);
    if (wordRow == null) return 1;
    final wordId = wordRow['word_id'] as int;
    final page = await _ds.getPageNumberForWordId(wordId) ?? 1;
    _ayahPageCache[key] = page;
    return page;
  }

  // خريطة عالمية: word_id -> (surah,ayah,word_position) — تُملأ تدريجيًا
  // حسب الحاجة فقط (لا نحمّل الـ83 ألف كلمة دفعة واحدة)
  final Map<int, MushafWordRef> _wordIdCache = {};

  @override
  Future<MushafPageContent> getMushafPage(int pageNumber) async {
    final layoutRows = await _ds.getMushafLayoutRows(pageNumber);

    final neededIds = <int>{};
    for (final row in layoutRows) {
      if (row['line_type'] == 'ayah') {
        final f = row['first_word_id'] as int?;
        final l = row['last_word_id'] as int?;
        if (f != null && l != null) {
          for (var id = f; id <= l; id++) {
            if (!_wordIdCache.containsKey(id)) neededIds.add(id);
          }
        }
      }
    }

    if (neededIds.isNotEmpty) {
      final minId = neededIds.reduce((a, b) => a < b ? a : b);
      final maxId = neededIds.reduce((a, b) => a > b ? a : b);
      final wordRows = await _ds.getWordIndexRowsInRange(minId, maxId);
      for (final w in wordRows) {
        final id = w['word_id'] as int;
        _wordIdCache[id] = MushafWordRef(
          surah: w['surah'] as int,
          ayah: w['ayah'] as int,
          wordPosition: w['word_position'] as int,
        );
      }
    }

    final lines = <MushafLine>[];
    for (final row in layoutRows) {
      final lineType = row['line_type'] as String;
      final isCentered = (row['is_centered'] as int) == 1;
      final lineNumber = row['line_number'] as int;

      switch (lineType) {
        case 'surah_name':
          lines.add(MushafLine(
            lineNumber: lineNumber,
            type: MushafLineType.surahName,
            isCentered: isCentered,
            surahNumber: row['surah_number'] as int?,
          ));
          break;
        case 'basmallah':
          lines.add(MushafLine(
            lineNumber: lineNumber,
            type: MushafLineType.basmallah,
            isCentered: isCentered,
          ));
          break;
        default:
          final f = row['first_word_id'] as int?;
          final l = row['last_word_id'] as int?;
          final words = <MushafWordRef>[];
          if (f != null && l != null) {
            for (var id = f; id <= l; id++) {
              final ref = _wordIdCache[id];
              if (ref != null) words.add(ref);
            }
          }
          lines.add(MushafLine(
            lineNumber: lineNumber,
            type: MushafLineType.ayah,
            isCentered: isCentered,
            words: words,
          ));
      }
    }

    return MushafPageContent(pageNumber: pageNumber, lines: lines);
  }
}
