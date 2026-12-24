import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ui/ornate_components.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../../domain/entities/quarter_marker.dart';
import '../../domain/entities/tafsir.dart' show AyahRef;
import '../riverpod/index_providers.dart';
import '../riverpod/quran_providers.dart';
import '../widgets/index_widgets.dart';
import '../widgets/reader_sheets.dart' show QuranSettingsDialog;

/// نتيجة الاختيار من الفهرس: آية (سورة/ربع حزب) أو صفحة (عرض احتياطي للأجزاء).
/// يستقبلها القارئ المصحفي فيقفز إلى الموضع بآلياته الحالية نفسها.
class QuranIndexResult {
  final int? surah;
  final int? ayah;
  final int? page;

  const QuranIndexResult.ayah(int this.surah, int this.ayah) : page = null;
  const QuranIndexResult.page(int this.page)
      : surah = null,
        ayah = null;
}

enum _IndexTab { surahs, juz }

/// شاشة الفهرس: تبويبا «فهرس السور» و«فهرس الأجزاء» داخل الإطار الموحَّد.
/// الإطار ثابت والقائمة وحدها تتمرر. تُغلق بنتيجة [QuranIndexResult].
class QuranIndexPage extends ConsumerStatefulWidget {
  final bool startOnJuz;
  const QuranIndexPage({super.key, this.startOnJuz = false});

  @override
  ConsumerState<QuranIndexPage> createState() => _QuranIndexPageState();
}

class _QuranIndexPageState extends ConsumerState<QuranIndexPage> {
  late _IndexTab _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.startOnJuz ? _IndexTab.juz : _IndexTab.surahs;
  }

  void _select(QuranIndexResult result) => Navigator.of(context).pop(result);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: QuranUiColors.purpleDeep,
      body: OrnatePageBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
            child: ParchmentPage(
              child: Column(
                children: [
                  Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      const SizedBox(width: 38),
                      Expanded(child: Text('الفهرس', textAlign: TextAlign.center, style: QuranUiText.title.copyWith(fontSize: 24))),
                      OrnateCloseButton(onTap: () => Navigator.of(context).maybePop(), size: 36),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      Expanded(
                        child: OrnateTab(
                          label: 'فهرس السور',
                          selected: _tab == _IndexTab.surahs,
                          onTap: () => setState(() => _tab = _IndexTab.surahs),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OrnateTab(
                          label: 'فهرس الأجزاء',
                          selected: _tab == _IndexTab.juz,
                          onTap: () => setState(() => _tab = _IndexTab.juz),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IndexSettingsButton(onTap: () => QuranSettingsDialog.show(context)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: _tab == _IndexTab.surahs ? _SurahTab(onSelect: _select) : _JuzTab(onSelect: _select),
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

class _IndexMessage extends StatelessWidget {
  final String text;
  const _IndexMessage(this.text);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(text, textAlign: TextAlign.center, style: QuranUiText.body.copyWith(color: QuranUiColors.mutedInk)),
      ),
    );
  }
}

// ============================================================
// تبويب السور
// ============================================================
class _SurahTab extends ConsumerWidget {
  final ValueChanged<QuranIndexResult> onSelect;
  const _SurahTab({required this.onSelect});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(surahListProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => const _IndexMessage('تعذّر تحميل فهرس السور'),
          data: (surahs) => ListView.builder(
            padding: const EdgeInsets.only(top: 4, bottom: 24),
            itemCount: surahs.length,
            itemBuilder: (context, i) {
              final s = surahs[i];
              return SurahIndexRow(surah: s, onTap: () => onSelect(QuranIndexResult.ayah(s.number, 1)));
            },
          ),
        );
  }
}

// ============================================================
// تبويب الأجزاء والأحزاب (هرمي: جزء ← حزب ← بطاقات)
// ============================================================
sealed class _IndexRow {
  const _IndexRow();
}

class _JuzRow extends _IndexRow {
  final int juz;
  const _JuzRow(this.juz);
}

class _HizbRow extends _IndexRow {
  final int hizb;
  const _HizbRow(this.hizb);
}

class _QuarterRow extends _IndexRow {
  final QuarterMarker marker;
  const _QuarterRow(this.marker);
}

List<_IndexRow> _flatten(List<JuzGroup> groups) {
  final rows = <_IndexRow>[];
  for (final juz in groups) {
    rows.add(_JuzRow(juz.juz));
    for (final hizb in juz.hizbs) {
      rows.add(_HizbRow(hizb.hizb));
      for (final q in hizb.quarters) {
        rows.add(_QuarterRow(q));
      }
    }
  }
  return rows;
}

class _JuzTab extends ConsumerWidget {
  final ValueChanged<QuranIndexResult> onSelect;
  const _JuzTab({required this.onSelect});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(quarterMarkersProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => const _IndexMessage('تعذّر تحميل فهرس الأجزاء'),
          data: (markers) {
            if (markers.isEmpty) return _JuzFallback(onSelect: onSelect);
            final rows = _flatten(groupQuarterMarkers(markers));
            return ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: rows.length,
              itemBuilder: (context, i) => switch (rows[i]) {
                _JuzRow(:final juz) => JuzHeading(juz: juz),
                _HizbRow(:final hizb) => HizbBanner(hizb: hizb),
                _QuarterRow(:final marker) => HizbEntryCard(
                    start: marker.ref,
                    startPage: marker.startPage,
                    endPage: marker.endPage,
                    quarterInHizb: marker.quarterInHizb,
                    onTap: () => onSelect(QuranIndexResult.ayah(marker.surah, marker.ayah)),
                  ),
              },
            );
          },
        );
  }
}

/// عرض احتياطي صادق: لا بيانات أرباع في القاعدة، فتُعرض بدايات الأجزاء فقط
/// (بلا شارة ربع ولا نطاق صفحات) مع تنبيه، ولا تُخترع أحزاب.
class _JuzFallback extends ConsumerWidget {
  final ValueChanged<QuranIndexResult> onSelect;
  const _JuzFallback({required this.onSelect});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refs = ref.watch(juzStartRefsProvider);
    final pages = ref.watch(juzStartPagesProvider);
    if (refs.hasError || pages.hasError) return const _IndexMessage('تعذّر تحميل فهرس الأجزاء');
    final r = refs.value;
    final p = pages.value;
    if (r == null || p == null) return const Center(child: CircularProgressIndicator());
    final count = r.length < p.length ? r.length : p.length;

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: count + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Text(
              'بيانات الأحزاب غير متوفرة في قاعدة البيانات الحالية، فتُعرض بدايات الأجزاء فقط.',
              textAlign: TextAlign.center,
              style: QuranUiText.label.copyWith(fontSize: 12, color: QuranUiColors.goldDark),
            ),
          );
        }
        final index = i - 1;
        return Column(
          children: [
            JuzHeading(juz: index + 1),
            HizbEntryCard(
              start: AyahRef(r[index].surah, r[index].ayah),
              startPage: p[index],
              onTap: () => onSelect(QuranIndexResult.page(p[index])),
            ),
          ],
        );
      },
    );
  }
}
