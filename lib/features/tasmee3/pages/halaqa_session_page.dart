import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../quran/core/ui/digits.dart';
import '../../quran/core/ui/ornate_components.dart';
import '../../quran/core/ui/quran_ui_tokens.dart';
import '../domain/halaqa_models.dart';
import '../domain/recitation_matcher.dart';
import '../providers/halaqa_controller.dart';
import '../providers/tasmee_providers.dart';
import '../widgets/halaqa_log_button.dart';
import '../widgets/halaqa_widgets.dart';
import 'tasmee_result_page.dart';

/// شاشة الحلقة الحيّة: الآيات والتقييم اللحظي ورسالة المعلّم وأزرار التحكم.
class HalaqaSessionPage extends ConsumerStatefulWidget {
  final HalaqaConfig config;
  const HalaqaSessionPage({super.key, required this.config});

  @override
  ConsumerState<HalaqaSessionPage> createState() => _HalaqaSessionPageState();
}

class _HalaqaSessionPageState extends ConsumerState<HalaqaSessionPage> {
  final Map<int, GlobalKey> _keys = {};

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(halaqaControllerProvider.notifier).start(widget.config));
  }

  Future<void> _leave() async {
    await ref.read(halaqaControllerProvider.notifier).abort();
    if (mounted) Navigator.of(context).pop();
  }

  void _scrollTo(int index) {
    final ctx = _keys[index]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350), curve: Curves.easeOut, alignment: 0.15);
    }
  }

  String _title(HalaqaState s) {
    if (s.mode == HalaqaMode.talqeen) return s.binding ? 'الربط من الحفظ' : 'التلقين';
    return 'التسميع';
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(halaqaControllerProvider);
    final controller = ref.read(halaqaControllerProvider.notifier);

    ref.listen<HalaqaState>(halaqaControllerProvider, (prev, next) {
      if (next.phase == HalaqaPhase.finished && prev?.phase != HalaqaPhase.finished && next.report != null) {
        Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => TasmeeResultPage(report: next.report!)));
        return;
      }
      if (prev?.current != next.current) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(next.current));
      }
    });

    return Scaffold(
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
                      Expanded(child: LogCopyTitle(child: Text(_title(s), textAlign: TextAlign.center, style: QuranUiText.title.copyWith(fontSize: 22)))),
                      OrnateCloseButton(onTap: _leave, size: 36),
                    ],
                  ),
                  _progressLine(s),
                  const SizedBox(height: 4),
                  Expanded(child: _body(s)),
                  _heardLine(s),
                  const SizedBox(height: 6),
                  SheikhBubble(
                    message: s.phase == HalaqaPhase.error ? (s.error ?? s.message) : s.message,
                    speaking: s.phase == HalaqaPhase.sheikhReciting || s.phase == HalaqaPhase.hesitating,
                  ),
                  const SizedBox(height: 10),
                  _controls(s, controller),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _progressLine(HalaqaState s) {
    if (s.ayahs.isEmpty) return const SizedBox(height: 6);
    final style = QuranUiText.label.copyWith(fontSize: 13, color: QuranUiColors.goldDark);
    if (s.mode == HalaqaMode.talqeen && !s.binding) {
      final dots = [
        for (var i = 0; i < s.target; i++)
          Icon(i < s.successes ? Icons.circle : Icons.circle_outlined, size: 12, color: QuranUiColors.purple),
      ];
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        textDirection: TextDirection.rtl,
        children: [
          Text('الآية ${toEasternArabicDigits(s.current + 1)} من ${toEasternArabicDigits(s.ayahs.length)}', style: style),
          const SizedBox(width: 10),
          ...dots,
        ],
      );
    }
    final parts = <String>[
      if (s.hints > 0) 'تلقينات: ${toEasternArabicDigits(s.hints)}',
      if (s.corrections > 0) 'تصحيحات: ${toEasternArabicDigits(s.corrections)}',
    ];
    return Text(
      parts.isEmpty ? 'سمّع من حفظك' : parts.join(' • '),
      textAlign: TextAlign.center,
      style: style,
    );
  }

  /// ما سمعه المتعرّف ومستوى صوت الميكروفون: يبيّن فورًا هل يلتقط صوتك وماذا يفهم
  Widget _heardLine(HalaqaState s) {
    if (s.phase != HalaqaPhase.listening && s.phase != HalaqaPhase.feedback) return const SizedBox.shrink();
    return Consumer(
      builder: (context, ref, _) {
        final level = ref.watch(micLevelProvider);
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              SizedBox(
                width: 54,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: level, minHeight: 6, color: QuranUiColors.purple, backgroundColor: QuranUiColors.parchment),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.phonemeTracking
                      ? 'يتابع الحروف والحركات'
                      : s.heard.isEmpty ? 'سمعتُ: —' : 'سمعتُ: ${s.heard}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.rtl,
                  style: QuranUiText.label.copyWith(fontSize: 12, color: QuranUiColors.mutedInk),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _body(HalaqaState s) {
    if (s.phase == HalaqaPhase.preparing) return const Center(child: CircularProgressIndicator());
    if (s.phase == HalaqaPhase.error && s.ayahs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(s.error ?? 'حدث خطأ', textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: QuranUiText.body.copyWith(color: HalaqaColors.wrong)),
        ),
      );
    }
    if (s.ayahs.isEmpty) return const SizedBox.shrink();

    // التلقين: آية واحدة كبيرة. التسميع والربط: كل الآيات.
    final indices = s.wholeRange ? [for (var i = 0; i < s.ayahs.length; i++) i] : [s.current];
    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      children: [
        for (final i in indices)
          KeyedSubtree(
            key: _keys.putIfAbsent(i, () => GlobalKey()),
            child: _ayahCard(s, i),
          ),
      ],
    );
  }

  Widget _ayahCard(HalaqaState s, int i) {
    final a = s.ayahs[i];
    final m = s.match;
    List<WordResult>? results;
    if (m != null) {
      results = s.wholeRange ? m.words.sublist(a.offset, a.offset + a.words.length) : m.words;
    }
    final hidden = !s.textVisible && s.phase != HalaqaPhase.feedback;
    return HalaqaAyahCard(
      ayah: a,
      highlight: s.wholeRange && i == s.current,
      child: AyahWordsView(
        ayah: a,
        results: results,
        hidden: hidden,
        fontSize: s.wholeRange ? 24 : 30,
      ),
    );
  }

  Widget _controls(HalaqaState s, HalaqaController c) {
    switch (s.phase) {
      case HalaqaPhase.preparing:
        return const SizedBox(height: 84);
      case HalaqaPhase.error:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          textDirection: TextDirection.rtl,
          children: [
            SizedBox(width: 120, child: OrnateTab(label: 'إعادة المحاولة', selected: true, onTap: () => c.start(widget.config))),
            const SizedBox(width: 10),
            SizedBox(width: 100, child: OrnateTab(label: 'رجوع', selected: false, onTap: _leave)),
          ],
        );
      case HalaqaPhase.ready:
        return Center(child: HalaqaMicButton(listening: false, onTap: c.beginTasmee));
      case HalaqaPhase.listening:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          textDirection: TextDirection.rtl,
          children: [
            SizedBox(
              width: 100,
              child: s.wholeRange
                  ? OrnateTab(label: 'لقّنّي', selected: false, onTap: c.requestHint)
                  : OrnateTab(label: 'تخطّي', selected: false, onTap: c.skipAyah),
            ),
            const HalaqaMicButton(listening: true),
            SizedBox(width: 100, child: OrnateTab(label: 'إنهاء', selected: true, onTap: c.finish)),
          ],
        );
      case HalaqaPhase.sheikhReciting:
      case HalaqaPhase.hesitating:
      case HalaqaPhase.feedback:
      case HalaqaPhase.finished:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const HalaqaMicButton(listening: false),
            if (s.mode == HalaqaMode.talqeen && !s.binding && s.phase != HalaqaPhase.finished) ...[
              const SizedBox(width: 14),
              SizedBox(width: 100, child: OrnateTab(label: 'تخطّي', selected: false, onTap: c.skipAyah)),
            ],
          ],
        );
    }
  }
}
