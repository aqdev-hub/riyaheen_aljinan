import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../quran/core/ui/digits.dart';
import '../../quran/core/ui/ornate_components.dart';
import '../../quran/core/ui/quran_ui_tokens.dart';
import '../../quran/domain/entities/reciter.dart';
import '../../quran/domain/entities/tafsir.dart' show AyahRef;
import '../../quran/presentation/riverpod/quran_providers.dart';
import '../data/sheikh_voice.dart';
import '../domain/halaqa_models.dart';
import '../domain/tasmee_grading.dart';
import '../providers/tasmee_providers.dart';
import '../widgets/halaqa_log_button.dart';
import '../widgets/halaqa_widgets.dart';
import 'halaqa_session_page.dart';

/// نتيجة التسميع: التقدير والدرجة، وكل آية بألوان كلماتها وأحكام التجويد في
/// المواضع الخاطئة، مع زر يسمعك الآية الصحيحة بصوت الشيخ.
///
/// حدّ صريح: التجويد هنا من بيانات الأحكام المخزَّنة في الكلمات التي أخطأتَ
/// فيها، لا من تحليل صوتك؛ المتعرّف لا يسمع المدّ ولا الغنّة.
class TasmeeResultPage extends ConsumerStatefulWidget {
  final HalaqaReport report;
  const TasmeeResultPage({super.key, required this.report});

  @override
  ConsumerState<TasmeeResultPage> createState() => _TasmeeResultPageState();
}

class _TasmeeResultPageState extends ConsumerState<TasmeeResultPage> {
  final SheikhVoice _voice = SheikhVoice();
  int? _playing;
  String? _audioMessage;

  @override
  void dispose() {
    _voice.dispose();
    super.dispose();
  }

  Future<void> _play(int index) async {
    final a = widget.report.ayahs[index];
    final settings = ref.read(tasmeeSettingsProvider);
    final reciter = reciterById(settings.sheikhId);
    setState(() {
      _playing = index;
      _audioMessage = null;
    });
    final ok = await _voice.playAyah(reciter, a.surah, a.ayah,
        allowNetwork: !settings.offlineOnly);
    if (!mounted) return;
    setState(() {
      _playing = null;
      if (!ok) {
        _audioMessage =
            'تعذّر تشغيل الصوت: لا اتصال بالإنترنت ولا ملف محمّل لهذه الآية';
      }
    });
  }

  void _again(HalaqaConfig config) {
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => HalaqaSessionPage(config: config)));
  }

  Color _percentColor(double p) {
    if (p >= 90) return HalaqaColors.correct;
    if (p >= 75) return HalaqaColors.hesitation;
    return HalaqaColors.wrong;
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final surahs = ref.watch(surahListProvider).value ?? const [];
    final names = {for (final s in surahs) s.number: s.name};
    final weak = r.weakAyahs();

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
                      Expanded(
                          child: LogCopyTitle(
                              child: Text(
                                  r.fromTalqeen
                                      ? 'نتيجة الربط'
                                      : 'نتيجة التسميع',
                                  textAlign: TextAlign.center,
                                  style: QuranUiText.title
                                      .copyWith(fontSize: 22)))),
                      OrnateCloseButton(
                          onTap: () => Navigator.of(context).maybePop(),
                          size: 36),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(top: 6, bottom: 8),
                      children: [
                        _gradeCard(r),
                        if (_audioMessage != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(_audioMessage!,
                                textAlign: TextAlign.center,
                                style: QuranUiText.label
                                    .copyWith(color: HalaqaColors.wrong)),
                          ),
                        for (var i = 0; i < r.ayahs.length; i++)
                          _ayahBlock(r, i, names),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      Expanded(
                          child: OrnateTab(
                              label: 'أعد التسميع',
                              selected: true,
                              onTap: () => _again(HalaqaConfig(
                                  mode: HalaqaMode.tasmee,
                                  from: AyahRef(
                                      r.ayahs.first.surah, r.ayahs.first.ayah),
                                  to: AyahRef(
                                      r.ayahs.last.surah, r.ayahs.last.ayah),
                                  showText: r.config.showText)))),
                      if (weak.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Expanded(
                          child: OrnateTab(
                            label: 'لقّن الضعيف',
                            selected: false,
                            onTap: () => _again(HalaqaConfig(
                              mode: HalaqaMode.talqeen,
                              from: AyahRef(r.ayahs[weak.first].surah,
                                  r.ayahs[weak.first].ayah),
                              to: AyahRef(r.ayahs[weak.last].surah,
                                  r.ayahs[weak.last].ayah),
                            )),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      Expanded(
                          child: OrnateTab(
                              label: 'رجوع',
                              selected: false,
                              onTap: () => Navigator.of(context).maybePop())),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _gradeCard(HalaqaReport r) {
    final percent = r.percent.round();
    final m = r.match;
    Widget stat(String label, int value, Color color) => Column(
          children: [
            Text(toEasternArabicDigits(value),
                style: QuranUiText.title.copyWith(fontSize: 22, color: color)),
            Text(label, style: QuranUiText.label.copyWith(fontSize: 12)),
          ],
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: QuranUiColors.cardFill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: QuranUiColors.gold, width: 1.6),
      ),
      child: Column(
        children: [
          Row(
            textDirection: TextDirection.rtl,
            children: [
              Container(
                width: 82,
                height: 82,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                      colors: [QuranUiColors.purple, QuranUiColors.purpleDeep],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter),
                  border: Border.all(color: QuranUiColors.gold, width: 3),
                ),
                child: Text('${toEasternArabicDigits(percent)}٪',
                    style: QuranUiText.title
                        .copyWith(fontSize: 24, color: QuranUiColors.ivory)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('التقدير: ${r.grade.label}',
                        style: QuranUiText.title.copyWith(
                            fontSize: 22, color: _percentColor(r.percent))),
                    const SizedBox(height: 2),
                    Text(r.grade.comment,
                        textDirection: TextDirection.rtl,
                        style: QuranUiText.body
                            .copyWith(fontSize: 14.5, height: 1.6)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'الدرجة لمطابقة الكلمات. الحركات والتجويد الصوتي خارج التقييم.',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            style: QuranUiText.label
                .copyWith(fontSize: 12, color: QuranUiColors.mutedInk),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            textDirection: TextDirection.rtl,
            children: [
              stat('صحيح', m.correct, HalaqaColors.correct),
              stat('خطأ', m.wrong, HalaqaColors.wrong),
              stat('ناقص', m.missing, HalaqaColors.missing),
              stat('زائد', m.extras.length, HalaqaColors.wrong),
              stat('تلقين', r.hints, HalaqaColors.hesitation),
              stat('تصحيح', r.totalCorrections, HalaqaColors.hesitation),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ayahBlock(HalaqaReport r, int i, Map<int, String> names) {
    final a = r.ayahs[i];
    final score = r.scores[i];
    final notes = <Widget>[];
    for (var k = 0; k < a.words.length; k++) {
      final rules = r.tajweedNotes[a.offset + k];
      if (rules == null) continue;
      notes.add(Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text('حكم «${a.words[k].text}» للمراجعة: ${rules.join('، ')}',
            textDirection: TextDirection.rtl,
            style: QuranUiText.label
                .copyWith(fontSize: 13, color: QuranUiColors.goldDark)),
      ));
    }
    if (score.corrections > 0) {
      notes.add(Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
            'قاطعك المعلّم ${toEasternArabicDigits(score.corrections)} مرة لتصحيح خطأ في هذه الآية',
            textDirection: TextDirection.rtl,
            style: QuranUiText.label
                .copyWith(fontSize: 13, color: HalaqaColors.wrong)),
      ));
    }
    return HalaqaAyahCard(
      ayah: a,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AyahWordsView(
              ayah: a,
              results: r.wordsOf(i),
              extras: r.extrasOf(i),
              fontSize: 24),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              textDirection: TextDirection.rtl,
              children: [
                Expanded(
                  child: Text(
                    'سورة ${names[a.surah] ?? a.surah} • ${toEasternArabicDigits(score.percent.round())}٪${score.prompted ? ' • لُقِّنت' : ''}',
                    textDirection: TextDirection.rtl,
                    style: QuranUiText.label.copyWith(
                        fontSize: 13, color: _percentColor(score.percent)),
                  ),
                ),
                if (_playing == i)
                  const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5))
                else
                  MiniRoundAction(
                      icon: Icons.headphones_rounded,
                      tooltip: 'اسمع الآية من الشيخ',
                      onTap: () => _play(i)),
              ],
            ),
          ),
          ...notes,
        ],
      ),
    );
  }
}
