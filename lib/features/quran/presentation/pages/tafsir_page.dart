import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/quran_design/quran_design.dart' show toEasternArabicDigits;
import '../../core/ui/ornate_components.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../../domain/entities/ayah.dart';
import '../../domain/entities/tafsir.dart';
import '../riverpod/quran_providers.dart';
import '../widgets/share_helpers.dart';

final availableTafsirTypesProvider = FutureProvider<List<TafsirType>>((ref) {
  return ref.watch(quranRepositoryProvider).getAvailableTafsirTypes();
});

final ayahsOfSurahProvider = FutureProvider.family<List<Ayah>, int>((ref, surah) {
  return ref.watch(quranRepositoryProvider).getAyahsForSurah(surah);
});

final tafsirOfSurahProvider = FutureProvider.family<List<Tafsir>, (int, TafsirType)>((ref, args) {
  return ref.watch(quranRepositoryProvider).getTafsirForSurah(args.$1, args.$2);
});

/// صفحة التفسير: بطاقات لكل آيات السورة تبدأ من الآية المختارة وتمتد لنهايتها،
/// مع تبديل بين المصادر المتوفرة. فقرة المجموعة (مثل 4:66–68) تُعرض مرة واحدة
/// عند أول آية فيها مع نطاقها الصحيح، وتُشير البطاقات التابعة إليها.
class QuranTafsirPage extends ConsumerStatefulWidget {
  final int surah;
  final int ayah;
  const QuranTafsirPage({super.key, required this.surah, required this.ayah});

  @override
  ConsumerState<QuranTafsirPage> createState() => _QuranTafsirPageState();
}

class _QuranTafsirPageState extends ConsumerState<QuranTafsirPage> {
  TafsirType? _type;

  @override
  Widget build(BuildContext context) {
    final typesAsync = ref.watch(availableTafsirTypesProvider);
    final surahAsync = ref.watch(surahByNumberProvider(widget.surah));
    final settings = ref.watch(quranSettingsProvider);
    final surahName = surahAsync.value?.name ?? '';

    return Scaffold(
      backgroundColor: QuranUiColors.purpleDeep,
      body: OrnatePageBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
            child: ParchmentPage(
              lantern: true,
              child: typesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('$e')),
                data: (types) {
                  final type = _type ?? (types.contains(settings.tafsirType) ? settings.tafsirType : types.first);
                  return Column(
                    children: [
                      Row(
                        textDirection: TextDirection.rtl,
                        children: [
                          const SizedBox(width: 38),
                          Expanded(
                            child: Text(
                              'تفسير الآية ${toEasternArabicDigits(widget.ayah)} من سورة $surahName',
                              textAlign: TextAlign.center,
                              style: QuranUiText.title.copyWith(fontSize: 20),
                            ),
                          ),
                          OrnateCloseButton(onTap: () => Navigator.of(context).maybePop(), size: 36),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        textDirection: TextDirection.rtl,
                        children: [
                          for (final t in types) ...[
                            Expanded(
                              child: OrnateTab(
                                label: t.shortLabel,
                                selected: t == type,
                                onTap: () {
                                  setState(() => _type = t);
                                  ref.read(quranSettingsProvider.notifier).setTafsirType(t);
                                },
                              ),
                            ),
                            if (t != types.last) const SizedBox(width: 6),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Expanded(child: _TafsirList(surah: widget.surah, startAyah: widget.ayah, type: type, surahName: surahName)),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TafsirList extends ConsumerWidget {
  final int surah;
  final int startAyah;
  final TafsirType type;
  final String surahName;
  const _TafsirList({required this.surah, required this.startAyah, required this.type, required this.surahName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ayahsAsync = ref.watch(ayahsOfSurahProvider(surah));
    final tafsirAsync = ref.watch(tafsirOfSurahProvider((surah, type)));

    if (ayahsAsync.isLoading || tafsirAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (ayahsAsync.hasError || tafsirAsync.hasError) {
      return Center(child: Text('${ayahsAsync.error ?? tafsirAsync.error}'));
    }
    final ayahs = ayahsAsync.value!;
    final tafsirs = {for (final t in tafsirAsync.value!) t.ayah: t};
    final visible = ayahs.where((a) => a.ayah >= startAyah).toList();

    if (visible.isEmpty) {
      return const Center(child: Text('لا توجد آيات', style: QuranUiText.body));
    }

    return ListView.builder(
      key: PageStorageKey('tafsir-$surah-${type.dbKey}'),
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      itemCount: visible.length,
      itemBuilder: (context, i) {
        final ayah = visible[i];
        final t = tafsirs[ayah.ayah];
        return _TafsirCard(
          ayah: ayah,
          tafsir: t,
          type: type,
          surahName: surahName,
          // أول بطاقة تعرض نص مجموعتها كاملًا حتى لو كانت آية تابعة (فُتح التفسير منها)
          showFull: t != null && (t.isLead || i == 0),
        );
      },
    );
  }
}

class _TafsirCard extends StatelessWidget {
  final Ayah ayah;
  final Tafsir? tafsir;
  final TafsirType type;
  final String surahName;
  final bool showFull;
  const _TafsirCard({required this.ayah, required this.tafsir, required this.type, required this.surahName, required this.showFull});

  String _rangeLabel(Tafsir t) {
    final a = toEasternArabicDigits(t.rangeStart.ayah);
    final b = toEasternArabicDigits(t.rangeEnd.ayah);
    return 'تفسير الآيات $a – $b';
  }

  String _composed() {
    final t = tafsir;
    final quote = formatAyahQuote(ayah.text, surahName, ayah.ayah);
    if (t == null || t.text.isEmpty) return quote;
    return '$quote\n\n${type.label}:\n${t.text}';
  }

  @override
  Widget build(BuildContext context) {
    final t = tafsir;
    final body = <Widget>[const SizedBox(height: 6)];
    if (t == null || t.text.isEmpty) {
      body.add(Text('لا يوجد نص لهذه الآية في هذا المصدر.', style: QuranUiText.body.copyWith(color: Colors.black45)));
    } else if (showFull) {
      if (t.isGrouped) {
        body.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(_rangeLabel(t), textDirection: TextDirection.rtl, style: QuranUiText.label.copyWith(color: QuranUiColors.goldDark, fontSize: 13)),
        ));
      }
      body.add(Text(t.text, textDirection: TextDirection.rtl, style: QuranUiText.body.copyWith(fontSize: 16.5)));
    } else {
      body.add(Text(
        'تفسير هذه الآية ضمن ${_rangeLabel(t)} المذكور عند الآية ${toEasternArabicDigits(t.rangeStart.ayah)}.',
        textDirection: TextDirection.rtl,
        style: QuranUiText.body.copyWith(fontSize: 14, color: QuranUiColors.ink.withValues(alpha: 0.6)),
      ));
    }

    return VerseCard(
      number: ayah.ayah,
      verseText: ayah.text,
      body: body,
      actions: [
        MiniRoundAction(
          icon: Icons.description_outlined,
          tooltip: 'نسخ',
          onTap: () {
            Clipboard.setData(ClipboardData(text: _composed()));
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم النسخ', style: TextStyle(fontFamily: QuranUiText.fontUi)), duration: Duration(seconds: 2)));
          },
        ),
        MiniRoundAction(
          icon: Icons.share_rounded,
          tooltip: 'مشاركة',
          onTap: () => shareRawText(_composed(), subject: 'تفسير آية'),
        ),
      ],
    );
  }
}
