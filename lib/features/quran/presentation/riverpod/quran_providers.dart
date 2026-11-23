import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/tajweed_colors.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../../data/datasources/quran_local_data_source.dart';
import '../../data/repositories/quran_repository_impl.dart';
import '../../domain/entities/mushaf_line.dart';
import '../../domain/entities/surah.dart';
import '../../domain/entities/tafsir.dart';
import '../../domain/repositories/quran_repository.dart';

// ============================================================
// المستودع (الحقن الوحيد للاعتمادية — لا Singleton ساكن)
// ============================================================
final quranRepositoryProvider = Provider<QuranRepository>((ref) {
  return QuranRepositoryImpl(QuranLocalDataSource.instance);
});

// ============================================================
// بيانات القراءة فقط (تُخزَّن مؤقتًا تلقائيًا بواسطة Riverpod)
// ============================================================
final surahListProvider = FutureProvider<List<Surah>>((ref) {
  return ref.watch(quranRepositoryProvider).getSurahList();
});

final surahByNumberProvider = FutureProvider.family<Surah?, int>((ref, number) {
  return ref.watch(quranRepositoryProvider).getSurahByNumber(number);
});

final mushafPageProvider = FutureProvider.family<MushafPageContent, int>((ref, page) {
  return ref.watch(quranRepositoryProvider).getMushafPage(page);
});

final juzStartPagesProvider = FutureProvider<List<int>>((ref) {
  return ref.watch(quranRepositoryProvider).getJuzStartPages();
});

// ============================================================
// إعدادات القرآن (محفوظة في SharedPreferences)
// ============================================================
class QuranSettingsState {
  final int lastSurah;
  final int lastAyah;
  final double fontSize;
  final TafsirType tafsirType;
  final Set<String> bookmarks;
  final bool tajweedEnabled;
  final int pageBackgroundColorValue;
  final String wirdUnit; // none | quarter | half | hizb | juz | pages
  /// تجاوزات المستخدم لألوان أحكام التجويد (مفتاح الحكم → قيمة اللون ARGB)
  final Map<String, int> tajweedColorOverrides;
  final int wirdPages;
  final int verseColorValue;
  final int textColorValue;
  final String studyFontFamily;
  final bool showSilentMark;
  final bool isLoaded;

  const QuranSettingsState({
    this.lastSurah = 1,
    this.lastAyah = 1,
    this.fontSize = 20.0,
    this.tafsirType = TafsirType.muyassar,
    this.bookmarks = const {},
    this.tajweedEnabled = true,
    this.pageBackgroundColorValue = QuranPageBackgrounds.defaultColorValue,
    this.wirdUnit = 'none',
    this.tajweedColorOverrides = const {},
    this.wirdPages = 10,
    this.verseColorValue = 0xFF4A3300,
    this.textColorValue = 0xFF3B3B3B,
    this.studyFontFamily = 'Uthmanic',
    this.showSilentMark = false,
    this.isLoaded = false,
  });

  QuranSettingsState copyWith({
    int? lastSurah,
    int? lastAyah,
    double? fontSize,
    TafsirType? tafsirType,
    Set<String>? bookmarks,
    bool? tajweedEnabled,
    int? pageBackgroundColorValue,
    String? wirdUnit,
    Map<String, int>? tajweedColorOverrides,
    int? wirdPages,
    int? verseColorValue,
    int? textColorValue,
    String? studyFontFamily,
    bool? showSilentMark,
    bool? isLoaded,
  }) {
    return QuranSettingsState(
      lastSurah: lastSurah ?? this.lastSurah,
      lastAyah: lastAyah ?? this.lastAyah,
      fontSize: fontSize ?? this.fontSize,
      tafsirType: tafsirType ?? this.tafsirType,
      bookmarks: bookmarks ?? this.bookmarks,
      tajweedEnabled: tajweedEnabled ?? this.tajweedEnabled,
      pageBackgroundColorValue: pageBackgroundColorValue ?? this.pageBackgroundColorValue,
      wirdUnit: wirdUnit ?? this.wirdUnit,
      tajweedColorOverrides: tajweedColorOverrides ?? this.tajweedColorOverrides,
      wirdPages: wirdPages ?? this.wirdPages,
      verseColorValue: verseColorValue ?? this.verseColorValue,
      textColorValue: textColorValue ?? this.textColorValue,
      studyFontFamily: studyFontFamily ?? this.studyFontFamily,
      showSilentMark: showSilentMark ?? this.showSilentMark,
      isLoaded: isLoaded ?? this.isLoaded,
    );
  }

  bool isBookmarked(int surah, int ayah) => bookmarks.contains('$surah:$ayah');

  /// ألوان الأحكام الفعلية (الافتراضية + تجاوزات المستخدم)
  Map<String, Color> get tajweedColors => TajweedColors.resolve(tajweedColorOverrides);

  /// قائمة الإشارات المرجعية كـ (surah, ayah) مرتبة
  List<(int, int)> get bookmarksList {
    return bookmarks.map((key) {
      final parts = key.split(':');
      return (int.parse(parts[0]), int.parse(parts[1]));
    }).toList()
      ..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  }
}

class QuranSettingsNotifier extends Notifier<QuranSettingsState> {
  static const _keyLastSurah = 'quran_last_surah';
  static const _keyLastAyah = 'quran_last_ayah';
  static const _keyFontSize = 'quran_font_size';
  static const _keyTafsirType = 'quran_tafsir_type';
  static const _keyBookmarks = 'quran_bookmarks';
  static const _keyTajweed = 'quran_tajweed_enabled';
  static const _keyBackgroundColor = 'quran_page_bg_color';
  static const _keyTajweedColors = 'quran_tajweed_colors';
  static const _keyWirdUnit = 'quran_wird_unit';
  static const _keyWirdPages = 'quran_wird_pages';
  static const _keyVerseColor = 'quran_verse_color';
  static const _keyTextColor = 'quran_text_color';
  static const _keyStudyFont = 'quran_study_font';
  static const _keySilentMark = 'quran_show_silent_mark';

  static const double minFontSize = 14.0;
  static const double maxFontSize = 40.0;

  @override
  QuranSettingsState build() {
    Future.microtask(_load);
    return const QuranSettingsState();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();

    final tafsirIndex = prefs.getInt(_keyTafsirType) ?? 0;
    final bookmarksJson = prefs.getString(_keyBookmarks);
    final bookmarks = <String>{};
    if (bookmarksJson != null) {
      final list = jsonDecode(bookmarksJson) as List<dynamic>;
      bookmarks.addAll(list.map((e) => e.toString()));
    }

    state = QuranSettingsState(
      lastSurah: prefs.getInt(_keyLastSurah) ?? 1,
      lastAyah: prefs.getInt(_keyLastAyah) ?? 1,
      fontSize: prefs.getDouble(_keyFontSize) ?? 20.0,
      tafsirType: TafsirType.values[tafsirIndex.clamp(0, TafsirType.values.length - 1)],
      bookmarks: bookmarks,
      tajweedEnabled: prefs.getBool(_keyTajweed) ?? true,
      pageBackgroundColorValue: prefs.getInt(_keyBackgroundColor) ?? QuranPageBackgrounds.defaultColorValue,
      wirdUnit: prefs.getString(_keyWirdUnit) ?? 'none',
      tajweedColorOverrides: _decodeColorOverrides(prefs.getString(_keyTajweedColors)),
      wirdPages: prefs.getInt(_keyWirdPages) ?? 10,
      verseColorValue: prefs.getInt(_keyVerseColor) ?? 0xFF4A3300,
      textColorValue: prefs.getInt(_keyTextColor) ?? 0xFF3B3B3B,
      studyFontFamily: prefs.getString(_keyStudyFont) ?? 'Uthmanic',
      showSilentMark: prefs.getBool(_keySilentMark) ?? false,
      isLoaded: true,
    );
  }

  Future<void> setLastRead(int surah, int ayah) async {
    state = state.copyWith(lastSurah: surah, lastAyah: ayah);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyLastSurah, surah);
    await prefs.setInt(_keyLastAyah, ayah);
  }

  Future<void> setFontSize(double size) async {
    final clamped = size.clamp(minFontSize, maxFontSize);
    state = state.copyWith(fontSize: clamped);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyFontSize, clamped);
  }

  Future<void> setTafsirType(TafsirType type) async {
    state = state.copyWith(tafsirType: type);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyTafsirType, type.index);
  }

  Future<void> setTajweedEnabled(bool enabled) async {
    state = state.copyWith(tajweedEnabled: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyTajweed, enabled);
  }

  Future<void> setPageBackgroundColor(int colorValue) async {
    state = state.copyWith(pageBackgroundColorValue: colorValue);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyBackgroundColor, colorValue);
  }

  static Map<String, int> _decodeColorOverrides(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in decoded.entries)
          if (TajweedColors.ruleColors.containsKey(e.key) && e.value is int) e.key: e.value as int,
      };
    } catch (_) {
      return const {}; // قيمة تالفة: نعود للألوان الافتراضية بدل الانهيار
    }
  }

  Future<void> _saveColorOverrides(Map<String, int> overrides) async {
    state = state.copyWith(tajweedColorOverrides: overrides);
    final prefs = await SharedPreferences.getInstance();
    if (overrides.isEmpty) {
      await prefs.remove(_keyTajweedColors);
    } else {
      await prefs.setString(_keyTajweedColors, jsonEncode(overrides));
    }
  }

  /// يغيّر لون حكم تجويدي واحد؛ إن طابق اللونُ الافتراضيَّ يُزال التجاوز
  Future<void> setTajweedColor(String rule, Color color) async {
    final updated = {...state.tajweedColorOverrides};
    if (color.toARGB32() == TajweedColors.ruleColors[rule]?.toARGB32()) {
      updated.remove(rule);
    } else {
      updated[rule] = color.toARGB32();
    }
    await _saveColorOverrides(updated);
  }

  Future<void> resetTajweedColor(String rule) async {
    final updated = {...state.tajweedColorOverrides}..remove(rule);
    await _saveColorOverrides(updated);
  }

  Future<void> resetAllTajweedColors() => _saveColorOverrides(const {});

  /// يحفظ خطة الورد: [unit] أحد none | quarter | half | hizb | juz | pages
  Future<void> setWird(String unit, {int? pages}) async {
    state = state.copyWith(wirdUnit: unit, wirdPages: pages);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyWirdUnit, unit);
    if (pages != null) await prefs.setInt(_keyWirdPages, pages);
  }

  /// حفظ دفعة واحدة لإعدادات نافذة "ضبط" (خط، ألوان، تجويد)
  Future<void> saveStudyAppearance({
    required double fontSize,
    required int verseColorValue,
    required int textColorValue,
    required String fontFamily,
    required bool tajweedEnabled,
    required bool showSilentMark,
  }) async {
    final clamped = fontSize.clamp(minFontSize, maxFontSize);
    state = state.copyWith(
      fontSize: clamped,
      verseColorValue: verseColorValue,
      textColorValue: textColorValue,
      studyFontFamily: fontFamily,
      tajweedEnabled: tajweedEnabled,
      showSilentMark: showSilentMark,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyFontSize, clamped);
    await prefs.setInt(_keyVerseColor, verseColorValue);
    await prefs.setInt(_keyTextColor, textColorValue);
    await prefs.setString(_keyStudyFont, fontFamily);
    await prefs.setBool(_keyTajweed, tajweedEnabled);
    await prefs.setBool(_keySilentMark, showSilentMark);
  }

  Future<void> toggleBookmark(int surah, int ayah) async {
    final key = '$surah:$ayah';
    final updated = {...state.bookmarks};
    if (!updated.remove(key)) updated.add(key);
    state = state.copyWith(bookmarks: updated);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBookmarks, jsonEncode(updated.toList()));
  }
}

final quranSettingsProvider =
    NotifierProvider<QuranSettingsNotifier, QuranSettingsState>(QuranSettingsNotifier.new);

// ============================================================
// حالة القارئ المصحفي: الصفحة الحالية والآية المحددة
// ============================================================
class MushafReaderState {
  final int currentPage;
  final int? selectedSurah;
  final int? selectedAyah;
  final bool toolbarVisible;

  const MushafReaderState({
    this.currentPage = 1,
    this.selectedSurah,
    this.selectedAyah,
    this.toolbarVisible = false,
  });

  bool get hasSelection => selectedSurah != null && selectedAyah != null;

  MushafReaderState copyWith({
    int? currentPage,
    int? selectedSurah,
    int? selectedAyah,
    bool? toolbarVisible,
    bool clearSelection = false,
  }) {
    return MushafReaderState(
      currentPage: currentPage ?? this.currentPage,
      selectedSurah: clearSelection ? null : (selectedSurah ?? this.selectedSurah),
      selectedAyah: clearSelection ? null : (selectedAyah ?? this.selectedAyah),
      toolbarVisible: toolbarVisible ?? this.toolbarVisible,
    );
  }
}

class MushafReaderNotifier extends Notifier<MushafReaderState> {
  @override
  MushafReaderState build() => const MushafReaderState();

  void setPage(int page) => state = state.copyWith(currentPage: page);

  /// يحدد آية؛ [showToolbar] = false لتحديدها (تظليلها) دون إظهار الشريط السفلي
  void selectAyah(int surah, int ayah, {bool showToolbar = true}) {
    state = state.copyWith(
      selectedSurah: surah,
      selectedAyah: ayah,
      toolbarVisible: showToolbar ? true : state.toolbarVisible,
    );
  }

  /// يغلق الشريط السفلي ويزيل تظليل الآية المحددة (لأي ضغطة خارج الشريط)
  void dismissToolbar() => state = state.copyWith(toolbarVisible: false, clearSelection: true);

  void clearSelection() => state = state.copyWith(clearSelection: true);

  void toggleToolbar() => state = state.copyWith(toolbarVisible: !state.toolbarVisible);

  void hideToolbar() => state = state.copyWith(toolbarVisible: false);
}

final mushafReaderProvider =
    NotifierProvider<MushafReaderNotifier, MushafReaderState>(MushafReaderNotifier.new);

// ============================================================
// معلومات لوحة القارئ السفلية (سورة، جزء، حزب، صفحة، البيان، الورد)
// ============================================================
class ReaderInfoKey {
  final int page;
  final int? surah;
  final int? ayah;
  final String wirdUnit;
  final int wirdPages;
  const ReaderInfoKey({required this.page, this.surah, this.ayah, required this.wirdUnit, required this.wirdPages});

  @override
  bool operator ==(Object other) =>
      other is ReaderInfoKey &&
      other.page == page &&
      other.surah == surah &&
      other.ayah == ayah &&
      other.wirdUnit == wirdUnit &&
      other.wirdPages == wirdPages;

  @override
  int get hashCode => Object.hash(page, surah, ayah, wirdUnit, wirdPages);
}

class ReaderInfo {
  final String surahName;
  final String revelationLabel;
  final int juz;
  final int? hizb; // null إن لم تُضمَّن بيانات الأرباع
  final int? quarterInHizb; // 1..4
  final int page;
  final int? wirdIndex; // null إن لم يحدد المستخدم وردًا أو تعذّر حسابه
  final bool hasQuarterData;

  const ReaderInfo({
    required this.surahName,
    required this.revelationLabel,
    required this.juz,
    required this.hizb,
    required this.quarterInHizb,
    required this.page,
    required this.wirdIndex,
    required this.hasQuarterData,
  });
}

/// موضع القراءة = الآية المحددة إن وُجدت، وإلا أول آية في الصفحة الحالية.
final readerInfoProvider = FutureProvider.family<ReaderInfo, ReaderInfoKey>((ref, key) async {
  final repo = ref.watch(quranRepositoryProvider);

  var surah = key.surah;
  var ayah = key.ayah;
  if (surah == null || ayah == null) {
    final content = await ref.watch(mushafPageProvider(key.page).future);
    for (final line in content.lines) {
      if (line.words.isNotEmpty) {
        surah = line.words.first.surah;
        ayah = line.words.first.ayah;
        break;
      }
    }
  }
  surah ??= 1;
  ayah ??= 1;

  final surahInfo = await repo.getSurahByNumber(surah);
  final juz = await repo.getJuzNumber(surah, ayah);
  final quarter = await repo.getQuarterIndex(surah, ayah);

  int? wird;
  switch (key.wirdUnit) {
    case 'pages':
      wird = ((key.page - 1) ~/ key.wirdPages) + 1;
      break;
    case 'juz':
      wird = juz;
      break;
    case 'quarter':
    case 'half':
    case 'hizb':
      if (quarter != null) {
        final size = key.wirdUnit == 'quarter' ? 1 : (key.wirdUnit == 'half' ? 2 : 4);
        wird = ((quarter - 1) ~/ size) + 1;
      }
      break;
  }

  return ReaderInfo(
    surahName: surahInfo?.name ?? '$surah',
    revelationLabel: surahInfo?.revelationLabel ?? '',
    juz: juz,
    hizb: quarter == null ? null : ((quarter - 1) ~/ 4) + 1,
    quarterInHizb: quarter == null ? null : ((quarter - 1) % 4) + 1,
    page: key.page,
    wirdIndex: wird,
    hasQuarterData: quarter != null,
  );
});
