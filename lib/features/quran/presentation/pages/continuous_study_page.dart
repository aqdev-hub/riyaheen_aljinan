import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/quran_design/quran_design.dart' show toEasternArabicDigits;
import '../../core/ui/ornate_components.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../../domain/entities/ayah.dart';
import '../riverpod/quran_providers.dart';
import '../widgets/reader_sheets.dart' show QuranSettingsDialog;

/// أنواع القراءة المتصلة الباقية (التفسير له صفحته المستقلة TafsirPage)
enum StudyMode { meanings, asbab }

extension on StudyMode {
  String get title => this == StudyMode.meanings ? 'معاني الكلمات' : 'سبب النزول';
}

/// قراءة متصلة صفحة بصفحة (بنفس ترقيم صفحات المصحف الـ604): كل آية تبدأ في
/// الصفحة داخل بطاقة، ومباشرة أسفلها معاني كلماتها أو سبب نزولها. بالهوية
/// البصرية نفسها لبقية شاشات القرآن.
class ContinuousStudyPage extends ConsumerStatefulWidget {
  final StudyMode mode;
  final int initialPage;

  const ContinuousStudyPage({super.key, required this.mode, required this.initialPage});

  @override
  ConsumerState<ContinuousStudyPage> createState() => _ContinuousStudyPageState();
}

class _ContinuousStudyPageState extends ConsumerState<ContinuousStudyPage> {
  late final PageController _controller = PageController(initialPage: widget.initialPage - 1);
  late int _currentPage = widget.initialPage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: QuranUiColors.purpleDeep,
      body: OrnatePageBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
            child: ParchmentPage(
              child: Column(
                children: [
                  OrnatePageHeader(
                    child: Text(widget.mode.title, textAlign: TextAlign.center, style: QuranUiText.title.copyWith(fontSize: 21)),
                  ),
                  Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      const SizedBox(width: 34),
                      Expanded(
                        child: Center(
                          child: Text('صفحة ${toEasternArabicDigits(_currentPage)}', style: QuranUiText.label.copyWith(fontSize: 15, color: QuranUiColors.goldDark)),
                        ),
                      ),
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                        icon: const Icon(Icons.settings_rounded, color: QuranUiColors.purple, size: 22),
                        onPressed: () => QuranSettingsDialog.show(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: 604,
                      onPageChanged: (i) => setState(() => _currentPage = i + 1),
                      itemBuilder: (context, index) => _PageBody(mode: widget.mode, pageNumber: index + 1),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PageBody extends ConsumerWidget {
  final StudyMode mode;
  final int pageNumber;
  const _PageBody({required this.mode, required this.pageNumber});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(quranRepositoryProvider);
    return FutureBuilder<List<Ayah>>(
      future: repo.getAyahsStartingOnPage(pageNumber),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final ayahs = snapshot.data!;
        if (ayahs.isEmpty) {
          return Center(child: Text('لا توجد آيات تبدأ في هذه الصفحة', style: QuranUiText.body.copyWith(color: Colors.black45)));
        }
        return ListView.builder(
          padding: const EdgeInsets.only(top: 4, bottom: 12),
          itemCount: ayahs.length,
          itemBuilder: (context, i) => _AyahBlock(ayah: ayahs[i], mode: mode),
        );
      },
    );
  }
}

class _AyahBlock extends ConsumerWidget {
  final Ayah ayah;
  final StudyMode mode;
  const _AyahBlock({required this.ayah, required this.mode});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(quranRepositoryProvider);
    Widget body;
    if (mode == StudyMode.meanings) {
      body = FutureBuilder(
        future: repo.getWordMeanings(surah: ayah.surah, ayah: ayah.ayah),
        builder: (context, snap) {
          final list = snap.data ?? const [];
          if (list.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final w in list)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: RichText(
                    textDirection: TextDirection.rtl,
                    text: TextSpan(
                      style: QuranUiText.body.copyWith(fontSize: 15, height: 1.7),
                      children: [
                        TextSpan(text: '${w.word} : ', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF6A1B9A))),
                        TextSpan(text: w.meaning),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      );
    } else {
      body = FutureBuilder(
        future: repo.getAsbabNuzul(ayah.surah, ayah.ayah),
        builder: (context, snap) {
          final asbab = snap.data;
          if (asbab == null) return const SizedBox.shrink();
          return Text(asbab.text, textDirection: TextDirection.rtl, style: QuranUiText.body.copyWith(fontSize: 15.5));
        },
      );
    }

    return VerseCard(
      number: ayah.ayah,
      verseText: ayah.text,
      body: [const SizedBox(height: 6), body],
    );
  }
}
