import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/quran_design/quran_design.dart' show toEasternArabicDigits;
import '../../core/ui/ornate_components.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../../domain/entities/ayah.dart';
import '../../domain/entities/surah.dart';
import '../../domain/entities/tafsir.dart';
import '../riverpod/quran_providers.dart';

/// صفحة البحث: تُغلق بنتيجة [AyahRef] عند اختيار آية ليقفز إليها القارئ.
class QuranSearchPage extends ConsumerStatefulWidget {
  /// السورة الحالية في القارئ (لخيار «السورة الحالية»)، أو null إن لم توجد
  final int? currentSurah;
  const QuranSearchPage({super.key, this.currentSurah});

  @override
  ConsumerState<QuranSearchPage> createState() => _QuranSearchPageState();
}

class _QuranSearchPageState extends ConsumerState<QuranSearchPage> {
  final _controller = TextEditingController();
  bool _currentSurahOnly = false;
  bool _loading = false;
  bool _searched = false;
  String _query = '';
  List<Ayah> _results = const [];
  Map<int, Surah> _surahs = const {};

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _controller.text.trim();
    FocusScope.of(context).unfocus();
    if (q.isEmpty) {
      setState(() {
        _results = const [];
        _searched = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _query = q;
    });
    final repo = ref.read(quranRepositoryProvider);
    if (_surahs.isEmpty) {
      final list = await repo.getSurahList();
      _surahs = {for (final s in list) s.number: s};
    }
    final results = await repo.searchInQuran(q, surahNumber: _currentSurahOnly ? widget.currentSurah : null);
    if (!mounted) return;
    setState(() {
      _results = results;
      _searched = true;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentName = widget.currentSurah == null ? null : ref.watch(surahByNumberProvider(widget.currentSurah!)).value?.name;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: QuranUiColors.purpleDeep,
      body: OrnatePageBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
            child: ParchmentPage(
              lantern: true,
              child: Column(
                children: [
                  Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      const SizedBox(width: 38),
                      const Expanded(child: Center(child: OrnateTitlePill(title: 'بحث'))),
                      OrnateCloseButton(onTap: () => Navigator.of(context).maybePop(), size: 36),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OrnateSearchField(controller: _controller, onSearch: _search),
                  const SizedBox(height: 8),
                  Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      SizedBox(width: 92, child: OrnateTab(label: 'الكل', selected: !_currentSurahOnly, onTap: () => _setScope(false))),
                      if (currentName != null) ...[
                        const SizedBox(width: 6),
                        SizedBox(width: 138, child: OrnateTab(label: 'سورة $currentName', selected: _currentSurahOnly, onTap: () => _setScope(true))),
                      ],
                      const Spacer(),
                      if (_searched)
                        Text('عدد النتائج: ${toEasternArabicDigits(_results.length)}', style: QuranUiText.label.copyWith(color: QuranUiColors.purple)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Expanded(child: _body()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _setScope(bool currentOnly) {
    setState(() => _currentSurahOnly = currentOnly);
    if (_controller.text.trim().isNotEmpty) _search();
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (!_searched) {
      return Center(child: Text('اكتب كلمة أو جزءًا من آية ثم اضغط على العدسة', textAlign: TextAlign.center, style: QuranUiText.body.copyWith(color: Colors.black45)));
    }
    if (_results.isEmpty) {
      return Center(child: Text('لا توجد نتائج', style: QuranUiText.title.copyWith(color: Colors.black45)));
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: _results.length,
      itemBuilder: (context, i) {
        final a = _results[i];
        return VerseCard(
          verseText: a.text,
          highlightQuery: _query,
          onTap: () => Navigator.of(context).pop(AyahRef(a.surah, a.ayah)),
          body: [
            const SizedBox(height: 6),
            _ReferenceLine(ayah: a, surahName: _surahs[a.surah]?.name ?? '${a.surah}'),
          ],
        );
      },
    );
  }
}

class _ReferenceLine extends ConsumerWidget {
  final Ayah ayah;
  final String surahName;
  const _ReferenceLine({required this.ayah, required this.surahName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<int>(
      future: ref.read(quranRepositoryProvider).getPageNumberForAyah(ayah.surah, ayah.ayah),
      builder: (context, snap) {
        final page = snap.data;
        final text = 'سورة $surahName : آية ${toEasternArabicDigits(ayah.ayah)}${page == null ? '' : ' : صفحة ${toEasternArabicDigits(page)}'}';
        return Row(
          textDirection: TextDirection.rtl,
          children: [
            const Icon(Icons.menu_book_rounded, size: 16, color: QuranUiColors.purple),
            const SizedBox(width: 6),
            Expanded(child: Text(text, textDirection: TextDirection.rtl, style: QuranUiText.label.copyWith(fontSize: 13, color: QuranUiColors.goldDark))),
          ],
        );
      },
    );
  }
}
