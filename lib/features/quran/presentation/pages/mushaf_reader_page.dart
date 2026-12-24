import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/quran_design/quran_design.dart';
import '../../core/ui/ornate_components.dart';
import '../../domain/entities/ayah.dart';
import '../../domain/entities/tafsir.dart';
import '../dialogs/ornate_dialogs.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../riverpod/audio_providers.dart';
import '../riverpod/quran_providers.dart';
import '../widgets/mushaf_page_view.dart';
import '../widgets/audio_panel.dart';
import '../widgets/reader_sheets.dart';
import 'quran_index_page.dart';
import 'quran_search_page.dart';
import 'tajweed_legend_page.dart';
import 'tafsir_page.dart';

/// القارئ المصحفي: 604 صفحة. الضغط على آية يحددها (تظليل أزرق متصل) ويُظهر
/// قائمة الإجراءات الدائرية ولوحة المعلومات السفلية؛ أي ضغطة خارجهما تغلقهما.
class MushafReaderPage extends ConsumerStatefulWidget {
  final int? surahNumber;
  final int? ayahNumber;
  final int? initialPage;

  const MushafReaderPage({super.key, this.surahNumber, this.ayahNumber, this.initialPage});

  @override
  ConsumerState<MushafReaderPage> createState() => _MushafReaderPageState();
}

class _MushafReaderPageState extends ConsumerState<MushafReaderPage> {
  PageController? _pageController;
  final GlobalKey _pageBoundaryKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final repo = ref.read(quranRepositoryProvider);
    var page = widget.initialPage ?? 1;
    final s = widget.surahNumber;
    final a = widget.ayahNumber ?? 1;

    if (widget.initialPage == null && s != null) {
      page = await repo.getPageNumberForAyah(s, a);
    }
    // نبدأ بلا تحديد ولا قوائم: يظهر التظليل والقائمة عند ضغط المستخدم على آية
    ref.read(mushafReaderProvider.notifier).dismissToolbar();

    if (!mounted) return;
    setState(() => _pageController = PageController(initialPage: page - 1));
    ref.read(mushafReaderProvider.notifier).setPage(page);
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  // ========================================
  // تنقل
  // ========================================
  void _jumpToPage(int page) {
    _pageController?.jumpToPage((page - 1).clamp(0, 603));
    ref.read(mushafReaderProvider.notifier).setPage(page);
  }

  Future<void> _jumpToSurah(int s, int a) async {
    final p = await ref.read(quranRepositoryProvider).getPageNumberForAyah(s, a);
    _jumpToPage(p);
    ref.read(mushafReaderProvider.notifier).selectAyah(s, a, showToolbar: false);
  }

  /// يفتح شاشة الفهرس ثم ينتقل إلى ما اختاره المستخدم بآليات التنقل نفسها
  /// (سورة/ربع حزب ← صفحة الآية مع تحديدها، جزء احتياطي ← الصفحة فقط)
  Future<void> _openIndex() async {
    final result = await Navigator.of(context).push<QuranIndexResult>(
      MaterialPageRoute(builder: (_) => const QuranIndexPage()),
    );
    if (result == null || !mounted) return;
    final s = result.surah;
    final a = result.ayah;
    final p = result.page;
    if (s != null && a != null) {
      await _jumpToSurah(s, a);
    } else if (p != null) {
      _jumpToPage(p);
    }
  }

  /// يتبع التلاوة: ينتقل إلى صفحة الآية الجارية ويظللها (ما لم تكن قائمة الإجراءات مفتوحة)
  Future<void> _followAudio(int s, int a) async {
    final page = await ref.read(quranRepositoryProvider).getPageNumberForAyah(s, a);
    if (!mounted) return;
    final ctl = _pageController;
    if (ctl != null && ctl.hasClients && ref.read(mushafReaderProvider).currentPage != page) {
      await ctl.animateToPage(page - 1, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
    }
    if (!mounted) return;
    if (!ref.read(mushafReaderProvider).toolbarVisible) {
      ref.read(mushafReaderProvider.notifier).selectAyah(s, a, showToolbar: false);
    }
  }

  void _onPageChanged(int index) {
    final pageNumber = index + 1;
    ref.read(mushafReaderProvider.notifier).setPage(pageNumber);
    ref.read(quranRepositoryProvider).getMushafPage(pageNumber).then((content) {
      for (final line in content.lines) {
        if (line.words.isNotEmpty) {
          final first = line.words.first;
          ref.read(quranSettingsProvider.notifier).setLastRead(first.surah, first.ayah);
          break;
        }
      }
    });
  }

  void _openSheet(String title, Widget Function(BuildContext, ScrollController) builder) {
    OrnateScrollSheet.show(context, title: title, builder: builder);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message, style: const TextStyle(fontFamily: 'Scheherazade')), duration: const Duration(seconds: 2)));
  }

  // ========================================
  // البناء
  // ========================================
  @override
  Widget build(BuildContext context) {
    final controller = _pageController;
    if (controller == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final reader = ref.watch(mushafReaderProvider);
    final audio = ref.watch(quranAudioProvider);
    ref.listen<QuranAudioState>(quranAudioProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) _toast(next.error!);
      final s = next.surah;
      final a = next.ayah;
      if (s != null && a != null && (prev?.surah != s || prev?.ayah != a)) _followAudio(s, a);
    });

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: Stack(
                children: [
                  RepaintBoundary(
                    key: _pageBoundaryKey,
                    child: PageView.builder(
                      controller: controller,
                      itemCount: 604,
                      onPageChanged: _onPageChanged,
                      itemBuilder: (context, index) {
                        final pageNumber = index + 1;
                        final pageAsync = ref.watch(mushafPageProvider(pageNumber));
                        return pageAsync.when(
                          loading: () => const Center(child: CircularProgressIndicator()),
                          error: (e, _) => Center(child: Text('$e')),
                          data: (content) => MushafPageView(pageNumber: pageNumber, content: content),
                        );
                      },
                    ),
                  ),
                  if (audio.active && !reader.toolbarVisible) _buildAudioBar(audio),
                  if (reader.toolbarVisible && reader.hasSelection) _buildOverlay(context, reader),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// شريط التلاوة الصغير (آية جارية + إيقاف مؤقت + إيقاف). الضغط على النص يعيد
  /// فتح لوحة الاستماع (بعد «إخفاء» اللوحة).
  Widget _buildAudioBar(QuranAudioState audio) {
    final name = ref.watch(surahByNumberProvider(audio.surah!)).value?.name ?? '';
    final stateLabel = audio.paused ? 'متوقف' : (audio.loading ? 'جارٍ التحميل' : (audio.waiting ? 'انتظار' : 'تلاوة'));
    final label = '$stateLabel: سورة $name - آية ${toEasternArabicDigits(audio.ayah!)}';
    return Positioned(
      left: 16,
      right: 16,
      bottom: 14,
      child: Material(
        color: QuranUiColors.purple,
        shape: StadiumBorder(side: BorderSide(color: QuranUiColors.gold.withValues(alpha: 0.9), width: 1.3)),
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              const Icon(Icons.headphones_rounded, color: QuranUiColors.goldLight, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showAudioPanel(context, start: AyahRef(audio.surah!, audio.ayah!)),
                  child: Text(
                    label,
                    textDirection: TextDirection.rtl,
                    overflow: TextOverflow.ellipsis,
                    style: QuranUiText.label.copyWith(color: QuranUiColors.ivory, fontSize: 14),
                  ),
                ),
              ),
              IconButton(
                tooltip: audio.paused ? 'استئناف' : 'إيقاف مؤقت',
                icon: Icon(audio.paused ? Icons.play_arrow_rounded : Icons.pause_rounded, color: QuranUiColors.goldLight),
                onPressed: () => ref.read(quranAudioProvider.notifier).togglePause(),
              ),
              IconButton(
                tooltip: 'إيقاف الاستماع',
                icon: const Icon(Icons.stop_circle_outlined, color: QuranUiColors.goldLight),
                onPressed: () => ref.read(quranAudioProvider.notifier).stop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// زر الاستماع في قائمة الإجراءات: يفتح لوحة الاستماع (القارئ، التكرار،
  /// الانتظار، المجموعة، التحميل) بدل بدء التلاوة مباشرة
  AyahAction _audioAction(AyahRef sel) {
    return AyahAction(
      icon: Icons.headphones_rounded,
      label: 'الاستماع',
      onTap: () {
        ref.read(mushafReaderProvider.notifier).hideToolbar();
        showAudioPanel(context, start: sel);
      },
    );
  }

  /// حاجز شفاف يغلق القائمة بأي ضغطة خارجها + القائمة + لوحة المعلومات
  Widget _buildOverlay(BuildContext context, MushafReaderState reader) {
    final settings = ref.watch(quranSettingsProvider);
    final selected = AyahRef(reader.selectedSurah!, reader.selectedAyah!);
    final bookmarked = settings.isBookmarked(selected.surah, selected.ayah);

    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => ref.read(mushafReaderProvider.notifier).dismissToolbar(),
            ),
          ),
          Align(
            alignment: const Alignment(0, -0.25),
            child: AyahActionsMenu(
              onDisabled: _toast,
              actions: _actions(selected, settings, bookmarked),
            ),
          ),
          Positioned(left: 0, right: 0, bottom: 0, child: _ReaderInfoPanel(reader: reader, settings: settings)),
        ],
      ),
    );
  }

  List<AyahAction> _actions(AyahRef sel, QuranSettingsState settings, bool bookmarked) {
    void closeMenu() => ref.read(mushafReaderProvider.notifier).hideToolbar();
    final hasBookmark = settings.bookmarks.isNotEmpty;

    return [
      _audioAction(sel),
      AyahAction(
        icon: Icons.menu_book_rounded,
        label: 'تفسير الآية',
        onTap: () {
          closeMenu();
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => QuranTafsirPage(surah: sel.surah, ayah: sel.ayah)));
        },
      ),
      const AyahAction(
        icon: Icons.article_outlined,
        label: 'إعراب الآية',
        onTap: _noop,
        enabled: false,
        disabledMessage: 'الإعراب غير متاح: لا توجد بيانات إعراب في المشروع بعد',
      ),
      AyahAction(
        icon: Icons.translate_rounded,
        label: 'معنى الآية',
        onTap: () {
          closeMenu();
          _openSheet('معنى الآية', (c, ctl) => AyahMeaningSheetContent(scrollController: ctl));
        },
      ),
      AyahAction(
        icon: Icons.pan_tool_alt_rounded,
        label: 'دعاء الختام',
        onTap: () {
          closeMenu();
          showKhatmDuaDialog(context);
        },
      ),
      AyahAction(
        icon: Icons.palette_outlined,
        label: settings.tajweedEnabled ? 'إيقاف التجويد' : 'تشغيل التجويد',
        onTap: () {
          closeMenu();
          ref.read(quranSettingsProvider.notifier).setTajweedEnabled(!settings.tajweedEnabled);
        },
      ),
      AyahAction(icon: Icons.image_outlined, label: 'مشاركة صورة', onTap: _sharePageImage),
      AyahAction(icon: Icons.share_rounded, label: 'مشاركة نص', onTap: _shareSelectedAyah),
      AyahAction(icon: Icons.description_outlined, label: 'نسخ الصفحة', onTap: _copyPage),
      AyahAction(icon: Icons.copy_rounded, label: 'نسخ الآية', onTap: _copySelectedAyah),
      AyahAction(
        icon: Icons.format_list_bulleted_rounded,
        label: 'الفهرس',
        onTap: () {
          closeMenu();
          _openIndex();
        },
      ),
      AyahAction(
        icon: Icons.search_rounded,
        label: 'بحث',
        onTap: () async {
          closeMenu();
          final result = await Navigator.of(context).push<AyahRef>(
            MaterialPageRoute(builder: (_) => QuranSearchPage(currentSurah: sel.surah)),
          );
          if (result != null) await _jumpToSurah(result.surah, result.ayah);
        },
      ),
      AyahAction(
        icon: bookmarked ? Icons.bookmark_remove_rounded : Icons.bookmark_add_outlined,
        label: bookmarked ? 'إزالة العلامة' : 'حفظ علامة',
        onTap: () {
          ref.read(quranSettingsProvider.notifier).toggleBookmark(sel.surah, sel.ayah);
          closeMenu();
          _toast(bookmarked ? 'أُزيلت العلامة' : 'تم حفظ العلامة');
        },
      ),
      AyahAction(
        icon: Icons.bookmarks_outlined,
        label: 'الذهاب للعلامة',
        enabled: hasBookmark,
        disabledMessage: 'لا توجد علامة محفوظة بعد',
        onTap: () {
          closeMenu();
          final (s, a) = settings.bookmarksList.first;
          _jumpToSurah(s, a);
        },
      ),
      AyahAction(
        icon: Icons.photo_size_select_actual_outlined,
        label: 'الخلفية',
        onTap: () {
          closeMenu();
          showBackgroundPickerDialog(context);
        },
      ),
    ];
  }

  static void _noop() {}

  void _openTajweedLegend() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TajweedLegendPage()));
  }

  // ========================================
  // الإجراءات
  // ========================================
  Future<void> _copySelectedAyah() async {
    final reader = ref.read(mushafReaderProvider);
    if (!reader.hasSelection) return;
    final ayah = await ref.read(quranRepositoryProvider).getAyah(reader.selectedSurah!, reader.selectedAyah!);
    ref.read(mushafReaderProvider.notifier).hideToolbar();
    if (ayah != null && mounted) copyAyahToClipboard(context, ayah);
  }

  Future<void> _shareSelectedAyah() async {
    final reader = ref.read(mushafReaderProvider);
    if (!reader.hasSelection) return;
    final repo = ref.read(quranRepositoryProvider);
    final ayah = await repo.getAyah(reader.selectedSurah!, reader.selectedAyah!);
    final surah = await repo.getSurahByNumber(reader.selectedSurah!);
    ref.read(mushafReaderProvider.notifier).hideToolbar();
    if (ayah != null && mounted) await shareAyahText(context, ayah, surah?.name ?? '${ayah.surah}');
  }

  /// يُزيل التظليل والقوائم أولًا ثم يلتقط الصفحة نظيفة ويشاركها
  Future<void> _sharePageImage() async {
    ref.read(mushafReaderProvider.notifier).dismissToolbar();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await sharePageImage(context, _pageBoundaryKey);
  }

  Future<void> _copyPage() async {
    final repo = ref.read(quranRepositoryProvider);
    final content = await repo.getMushafPage(ref.read(mushafReaderProvider).currentPage);
    final seen = <String>{};
    final ayahs = <Ayah>[];
    for (final line in content.lines) {
      for (final w in line.words) {
        if (seen.add('${w.surah}:${w.ayah}')) {
          final a = await repo.getAyah(w.surah, w.ayah);
          if (a != null) ayahs.add(a);
        }
      }
    }
    ref.read(mushafReaderProvider.notifier).hideToolbar();
    if (mounted) copyPageToClipboard(context, ayahs);
  }

  // ========================================
  // الترويسة
  // ========================================
  Widget _buildHeader(BuildContext context) {
    final reader = ref.watch(mushafReaderProvider);
    final pageAsync = ref.watch(mushafPageProvider(reader.currentPage));
    int? surahNumber;
    for (final line in pageAsync.value?.lines ?? const []) {
      if (line.words.isNotEmpty) {
        surahNumber = line.words.first.surah;
        break;
      }
    }

    return Container(
      color: const Color(0xFF4A1F6B),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          IconButton(
            icon: const Icon(Icons.settings_rounded, color: Colors.white, size: 20),
            onPressed: () => QuranSettingsDialog.show(context, onOpenTajweedLegend: _openTajweedLegend),
          ),
          IconButton(
            tooltip: 'شرح ألوان التجويد',
            icon: const Icon(Icons.palette_outlined, color: Colors.white, size: 20),
            onPressed: _openTajweedLegend,
          ),
          Text(toEasternArabicDigits(reader.currentPage), style: const TextStyle(fontFamily: 'Scheherazade', color: Colors.white)),
          const Spacer(),
          if (surahNumber != null)
            Consumer(builder: (context, ref, __) {
              final surahAsync = ref.watch(surahByNumberProvider(surahNumber!));
              return Text(
                surahAsync.value != null ? 'سورة ${surahAsync.value!.name}' : '',
                style: const TextStyle(fontFamily: 'Scheherazade', fontWeight: FontWeight.bold, color: Colors.white),
              );
            }),
        ],
      ),
    );
  }
}

/// لوحة المعلومات السفلية: القيم كلها من بيانات القاعدة، وخانة الورد تعرض
/// «غير محدد» حتى يختار المستخدم مقدارًا (بالضغط عليها).
class _ReaderInfoPanel extends ConsumerWidget {
  final MushafReaderState reader;
  final QuranSettingsState settings;
  const _ReaderInfoPanel({required this.reader, required this.settings});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = ReaderInfoKey(
      page: reader.currentPage,
      surah: reader.selectedSurah,
      ayah: reader.selectedAyah,
      wirdUnit: settings.wirdUnit,
      wirdPages: settings.wirdPages,
    );
    final info = ref.watch(readerInfoProvider(key));
    return info.when(
      loading: () => const SizedBox(height: 90),
      error: (e, _) => const SizedBox.shrink(),
      data: (i) {
        final cells = <InfoCellData>[
          InfoCellData(icon: Icons.menu_book_rounded, label: 'سورة', value: i.surahName),
          InfoCellData(icon: Icons.auto_stories_rounded, label: 'جزء', value: toEasternArabicDigits(i.juz)),
          if (i.hizb != null)
            InfoCellData(
              icon: Icons.star_rounded,
              label: 'حزب',
              value: i.quarterInHizb != null && i.quarterInHizb! > 1
                  ? '${toEasternArabicDigits(i.hizb!)} • ربع ${toEasternArabicDigits(i.quarterInHizb!)}'
                  : toEasternArabicDigits(i.hizb!),
            ),
          InfoCellData(icon: Icons.mosque_rounded, label: 'البيان', value: i.revelationLabel),
          InfoCellData(
            icon: Icons.edit_note_rounded,
            label: 'ورد',
            value: i.wirdIndex == null ? 'غير محدد' : toEasternArabicDigits(i.wirdIndex!),
            onTap: () => showWirdPickerDialog(context, hasQuarterData: i.hasQuarterData),
          ),
          InfoCellData(icon: Icons.description_outlined, label: 'صفحة', value: toEasternArabicDigits(i.page)),
        ];
        return BottomInfoPanel(cells: cells);
      },
    );
  }
}
