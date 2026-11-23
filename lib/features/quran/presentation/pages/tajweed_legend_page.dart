import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/tajweed_colors.dart';
import '../../core/ui/ornate_components.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../../core/ui/tajweed_text_utils.dart';
import '../../data/static/tajweed_rules_info.dart';
import '../../domain/entities/tajweed_annotation.dart';
import '../dialogs/ornate_dialogs.dart';
import '../riverpod/quran_providers.dart';
import '../widgets/tajweed_text.dart';

/// مثال حيّ لحكم: كلمة (أو كلمتان) من آية حقيقية بأحكامها كما في بيانات التجويد
class ExampleSnippet {
  final String text;
  final List<TajweedAnnotation> annotations;
  const ExampleSnippet(this.text, this.annotations);
}

final tajweedExampleProvider = FutureProvider.family<ExampleSnippet?, String>((ref, ruleKey) async {
  final info = tajweedRules.firstWhere((r) => r.key == ruleKey);
  final ayah = await ref.watch(quranRepositoryProvider).getAyah(info.exampleSurah, info.exampleAyah);
  if (ayah == null) return null;
  final matches = ayah.tajweed.where((a) => a.rule == ruleKey).toList();
  if (matches.isEmpty) return null;

  final text = ayah.text;
  final first = matches.first;
  var ws = first.start.clamp(0, text.length);
  while (ws > 0 && text[ws - 1] != ' ') {
    ws--;
  }
  var we = first.end.clamp(0, text.length);
  while (we < text.length && text[we] != ' ') {
    we++;
  }
  if (info.includeNextWord && we < text.length) {
    var next = we + 1;
    while (next < text.length && text[next] != ' ') {
      next++;
    }
    we = next;
  }

  final snippet = text.substring(ws, we);
  final local = <TajweedAnnotation>[
    for (final a in ayah.tajweed)
      if (a.end > ws && a.start < we)
        TajweedAnnotation(
          start: (a.start - ws).clamp(0, snippet.length),
          end: (a.end - ws).clamp(0, snippet.length),
          rule: a.rule,
        ),
  ];
  return ExampleSnippet(snippet, local);
});

/// شرح أحكام التجويد مع تخصيص لون كل حكم. تُحفظ الألوان في إعدادات المستخدم
/// وتنعكس فورًا على المصحف وعلى الشرح والأمثلة نفسها.
class TajweedLegendPage extends ConsumerWidget {
  const TajweedLegendPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(quranSettingsProvider);
    final hasOverrides = settings.tajweedColorOverrides.isNotEmpty;

    final children = <Widget>[];
    for (final group in tajweedRuleGroups) {
      children.add(Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Column(
          children: [
            Text(group.title, textAlign: TextAlign.center, style: QuranUiText.title.copyWith(fontSize: 17, color: QuranUiColors.purple)),
            const GoldDivider(width: 180),
          ],
        ),
      ));
      for (final rule in tajweedRules.where((r) => r.groupId == group.id)) {
        children.add(_RuleCard(info: rule));
      }
    }

    return Scaffold(
      backgroundColor: QuranUiColors.purpleDeep,
      body: OrnatePageBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
            child: ParchmentPage(
              child: Column(
                children: [
                  Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      const SizedBox(width: 38),
                      Expanded(child: Text('ألوان أحكام التجويد', textAlign: TextAlign.center, style: QuranUiText.title.copyWith(fontSize: 21))),
                      OrnateCloseButton(onTap: () => Navigator.of(context).maybePop(), size: 36),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'اضغط على اللون لتغييره؛ يتحدّث الشرح والمثال والمصحف فورًا.',
                    textAlign: TextAlign.center,
                    style: QuranUiText.label.copyWith(fontSize: 13, color: QuranUiColors.goldDark),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: 220,
                    child: Opacity(
                      opacity: hasOverrides ? 1 : 0.45,
                      child: OrnateTab(
                        label: 'إعادة الألوان الافتراضية',
                        selected: hasOverrides,
                        onTap: () {
                          if (!hasOverrides) return;
                          ref.read(quranSettingsProvider.notifier).resetAllTajweedColors();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('أُعيدت الألوان الافتراضية', style: TextStyle(fontFamily: QuranUiText.fontUi)), duration: Duration(seconds: 2)),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 20),
                      children: children,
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

class _RuleCard extends ConsumerWidget {
  final TajweedRuleInfo info;
  const _RuleCard({required this.info});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(quranSettingsProvider);
    final color = settings.tajweedColors[info.key] ?? TajweedColors.colorFor(info.key);
    final defaultColor = TajweedColors.colorFor(info.key);
    final overridden = settings.tajweedColorOverrides.containsKey(info.key);
    final bg = Color(settings.pageBackgroundColorValue);
    final lowContrast = contrastRatio(color, bg) < 2.0;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: QuranUiColors.cardBorder, width: 1.2)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
        decoration: BoxDecoration(
          color: QuranUiColors.cardFill,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: QuranUiColors.cardBorder.withValues(alpha: 0.55), width: 0.8),
        ),
        child: Row(
          textDirection: TextDirection.rtl,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Swatch(color: color, onTap: () => showTajweedColorPicker(context, ruleKey: info.key)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      Flexible(child: Text(info.title, style: QuranUiText.title.copyWith(fontSize: 18))),
                      if (overridden) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: QuranUiColors.gold.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(8)),
                          child: Text('مخصّص', style: QuranUiText.label.copyWith(fontSize: 11)),
                        ),
                      ],
                      const Spacer(),
                      if (overridden)
                        GestureDetector(
                          onTap: () => ref.read(quranSettingsProvider.notifier).resetTajweedColor(info.key),
                          child: const Tooltip(message: 'إعادة اللون الافتراضي', child: Icon(Icons.restart_alt_rounded, size: 22, color: QuranUiColors.purple)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(info.description, textDirection: TextDirection.rtl, style: QuranUiText.body.copyWith(fontSize: 14.5, height: 1.8)),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(
                      style: QuranUiText.label.copyWith(fontSize: 13),
                      children: [
                        const TextSpan(text: 'يظهر في المصحف بهذا اللون '),
                        WidgetSpan(alignment: PlaceholderAlignment.middle, child: _Dot(color: color)),
                        if (overridden) ...[
                          const TextSpan(text: '  (الافتراضي '),
                          WidgetSpan(alignment: PlaceholderAlignment.middle, child: _Dot(color: defaultColor)),
                          const TextSpan(text: ')'),
                        ],
                      ],
                    ),
                    textDirection: TextDirection.rtl,
                  ),
                  if (lowContrast)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text('تنبيه: قد يصعب قراءة هذا اللون على خلفية المصحف الحالية', style: QuranUiText.label.copyWith(fontSize: 12, color: const Color(0xFFB26A00))),
                    ),
                  const SizedBox(height: 6),
                  _Example(ruleKey: info.key, background: bg),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Example extends ConsumerWidget {
  final String ruleKey;
  final Color background;
  const _Example({required this.ruleKey, required this.background});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(quranSettingsProvider);
    final async = ref.watch(tajweedExampleProvider(ruleKey));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(10), border: Border.all(color: QuranUiColors.cardBorder.withValues(alpha: 0.5))),
      child: async.when(
        loading: () => const SizedBox(height: 36, child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))),
        error: (e, _) => const SizedBox.shrink(),
        data: (snippet) {
          if (snippet == null) return Text('لا يتوفر مثال', style: QuranUiText.label);
          final shown = settings.showSilentMark ? StrippedText(snippet.text, snippet.annotations) : stripSilentMark(snippet.text, snippet.annotations);
          const style = TextStyle(fontFamily: QuranUiText.fontQuran, fontSize: 28, height: 1.8, color: Color(0xFF1A1A1A));
          return Text.rich(
            TextSpan(
              style: style,
              children: TajweedText.buildSpans(
                text: shown.text,
                annotations: shown.annotations,
                style: style,
                colors: settings.tajweedColors,
              ),
            ),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
          );
        },
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  final Color color;
  final VoidCallback onTap;
  const _Swatch({required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'تغيير اللون',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: QuranUiColors.gold, width: 2.4),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3, offset: Offset(0, 1))],
          ),
          child: const Icon(Icons.edit_rounded, size: 18, color: Colors.white70),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  const _Dot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.black38, width: 0.8)),
    );
  }
}
