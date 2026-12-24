import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../quran/core/ui/digits.dart';
import '../../quran/core/ui/ornate_components.dart';
import '../../quran/core/ui/quran_ui_tokens.dart';
import '../../quran/data/audio/audio_file_store.dart';
import '../../quran/domain/audio/audio_logic.dart';
import '../../quran/domain/entities/reciter.dart';
import '../../quran/domain/entities/surah.dart';
import '../../quran/domain/entities/tafsir.dart' show AyahRef;
import '../../quran/presentation/riverpod/quran_providers.dart';
import '../domain/halaqa_models.dart';
import '../domain/memorization_logic.dart';
import '../domain/recitation_matcher.dart';
import '../data/muaalem_advisory.dart';
import '../providers/tasmee_providers.dart';
import '../widgets/halaqa_log_button.dart';
import '../widgets/halaqa_widgets.dart';
import 'halaqa_session_page.dart';

enum _Entry { talqeen, tasmee, review }

/// قسم التسميع: حلقة تحفيظ بصوت الشيخ الحصري.
/// تلقين (يتلو الشيخ وتكرّر ثم تربط من الحفظ) · تسميع (تتلو من حفظك ويقدّر لك
/// المعلّم) · مراجعة (آيات حان موعد مراجعتها بالتباعد).
class Tasmee3Page extends ConsumerStatefulWidget {
  const Tasmee3Page({super.key});

  @override
  ConsumerState<Tasmee3Page> createState() => _Tasmee3PageState();
}

class _Tasmee3PageState extends ConsumerState<Tasmee3Page> {
  _Entry _entry = _Entry.tasmee;
  int _fromSurah = 1, _fromAyah = 1, _toSurah = 1, _toAyah = 7;
  bool _showText = false;

  // تجهيز الصوت دون إنترنت
  bool _preparing = false;
  bool _cancelPrepare = false;
  int _prepDone = 0, _prepTotal = 0;
  String? _prepMessage;

  AyahRef get _from => AyahRef(_fromSurah, _fromAyah);
  AyahRef get _to => AyahRef(_toSurah, _toAyah);

  Map<int, int> _counts(List<Surah> surahs) =>
      {for (final s in surahs) s.number: s.ayahCount};
  int _ayahCount(List<Surah> surahs, int surah) {
    for (final s in surahs) {
      if (s.number == surah) return s.ayahCount;
    }
    return 286;
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text,
            style: const TextStyle(fontFamily: QuranUiText.fontUi))));
  }

  void _useLastRead(List<Surah> surahs) {
    final last = ref.read(quranSettingsProvider);
    final total = _ayahCount(surahs, last.lastSurah);
    setState(() {
      _fromSurah = last.lastSurah;
      _fromAyah = last.lastAyah;
      _toSurah = last.lastSurah;
      _toAyah = (last.lastAyah + 4).clamp(1, total);
    });
  }

  ({AyahRef from, AyahRef to})? _range() {
    if (_entry == _Entry.review) {
      return suggestReviewRange(ref.read(memorizationProvider), DateTime.now());
    }
    return (from: _from, to: _to);
  }

  Future<void> _showTeacherHelp() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('عن المعلّم القرآني'),
        content: const SingleChildScrollView(
          child: Text(muaalemAdvisoryArabic, textDirection: TextDirection.rtl),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final license =
                  await rootBundle.loadString('assets/recitation/LICENSE.txt');
              final notice =
                  await rootBundle.loadString('assets/recitation/NOTICE.txt');
              if (!context.mounted) return;
              await showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('ترخيص المعلّم وإشعاراته'),
                  content: SingleChildScrollView(
                    child: SelectableText('$notice\n\n$license'),
                  ),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('إغلاق')),
                  ],
                ),
              );
            },
            child: const Text('الترخيص'),
          ),
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق')),
        ],
      ),
    );
  }

  Future<bool> _acceptTeacherNotice() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('muaalem_notice_seen') == true) return true;
    if (!mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('قبل استخدام المعلّم القرآني'),
        content:
            const Text(muaalemAdvisoryArabic, textDirection: TextDirection.rtl),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('رجوع')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('متابعة')),
        ],
      ),
    );
    if (accepted == true) await prefs.setBool('muaalem_notice_seen', true);
    return accepted == true;
  }

  Future<void> _start() async {
    final range = _range();
    if (range == null) {
      _snack('لا توجد آيات مستحقة للمراجعة الآن');
      return;
    }
    if (range.from.compareTo(range.to) > 0) {
      _snack('بداية النطاق بعد نهايته');
      return;
    }
    if (!await _acceptTeacherNotice() || !mounted) return;
    final config = HalaqaConfig(
      mode: _entry == _Entry.talqeen ? HalaqaMode.talqeen : HalaqaMode.tasmee,
      from: range.from,
      to: range.to,
      showText: _showText,
    );
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => HalaqaSessionPage(config: config)));
  }

  Future<void> _prepareOffline(List<Surah> surahs) async {
    final range = _range();
    if (range == null || range.from.compareTo(range.to) > 0) {
      _snack('اختر نطاقًا صالحًا أولًا');
      return;
    }
    final refs = ayahRange(range.from, range.to, _counts(surahs));
    final reciter = reciterById(ref.read(tasmeeSettingsProvider).sheikhId);
    final correctionReciter = reciterById('husary_muallim');
    final reciters = [
      reciter,
      if (reciter.id != correctionReciter.id) correctionReciter
    ];
    setState(() {
      _preparing = true;
      _cancelPrepare = false;
      _prepMessage = null;
      _prepDone = 0;
      _prepTotal = refs.length * reciters.length;
    });
    var completed = 0;
    var failed = 0;
    var cancelled = false;
    try {
      for (final voice in reciters) {
        final result = await AudioFileStore.instance.downloadMany(
          voice,
          refs,
          onProgress: (d, t) {
            if (mounted) setState(() => _prepDone = completed + d);
          },
          cancelled: () => _cancelPrepare || !mounted,
        );
        failed += result.failed;
        if (result.cancelled) {
          cancelled = true;
          break;
        }
        completed += refs.length;
      }
    } on Object {
      failed++;
    }
    if (!mounted) return;
    setState(() {
      _preparing = false;
      _prepMessage = cancelled
          ? 'أُلغي التجهيز'
          : failed > 0
              ? 'تعذّر تحميل $failed ملف، تحقق من الاتصال وأعد المحاولة'
              : 'صوت الشيخ والتصحيحات جاهزان لهذا النطاق دون إنترنت';
    });
  }

  @override
  Widget build(BuildContext context) {
    final surahs = ref.watch(surahListProvider).value ?? const <Surah>[];
    final settings = ref.watch(tasmeeSettingsProvider);
    final memories = ref.watch(memorizationProvider);
    final now = DateTime.now();
    final learned = memories.values.where((m) => m.level >= 1).length;
    final due =
        memories.values.where((m) => m.level >= 1 && isDue(m, now)).length;
    final suggestion = suggestReviewRange(memories, now);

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
                      IconButton(
                        tooltip: 'عن المعلّم القرآني',
                        onPressed: _showTeacherHelp,
                        icon: const Icon(Icons.help_outline),
                        color: QuranUiColors.goldDark,
                      ),
                      Expanded(
                          child: LogCopyTitle(
                              child: Text('التسميع',
                                  textAlign: TextAlign.center,
                                  style: QuranUiText.title
                                      .copyWith(fontSize: 24)))),
                      OrnateCloseButton(
                          onTap: () => Navigator.of(context).maybePop(),
                          size: 36),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(top: 6, bottom: 10),
                      children: [
                        const SheikhBubble(
                            message:
                                'حلقة تحفيظ: تسمع الآية من الشيخ وتكرّرها، ثم تسمّع من حفظك ويقدّر لك المعلّم، ويلقّنك إن تعثّرت.'),
                        Padding(
                          padding: const EdgeInsets.only(top: 4, right: 64),
                          child: Text('التلاوة بصوت الشيخ محمود خليل الحصري',
                              textDirection: TextDirection.rtl,
                              style: QuranUiText.label.copyWith(
                                  fontSize: 12, color: QuranUiColors.goldDark)),
                        ),
                        const SizedBox(height: 10),
                        _entryTabs(),
                        const SizedBox(height: 6),
                        Text(_entryHelp(),
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.rtl,
                            style: QuranUiText.label.copyWith(
                                fontSize: 13,
                                color: QuranUiColors.mutedInk,
                                height: 1.5)),
                        const SizedBox(height: 10),
                        if (_entry == _Entry.review)
                          _reviewBox(suggestion, surahs)
                        else
                          _rangeBox(surahs),
                        const SizedBox(height: 10),
                        _progressBox(learned, due),
                        const SizedBox(height: 10),
                        _optionsBox(settings),
                        const SizedBox(height: 10),
                        _prepareBox(surahs),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                      width: 200,
                      child: OrnateTab(
                          label: 'ابدأ الحلقة', selected: true, onTap: _start)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _entryHelp() {
    switch (_entry) {
      case _Entry.talqeen:
        return 'لحفظ جديد: يتلو الشيخ الآية وتكرّرها بعده (آخر مرة من حفظك)، ثم تربط الآيات كلها.';
      case _Entry.tasmee:
        return 'اختر آيات حفظتها وسمّعها؛ يُقدَّر لك الحفظ ويُبيَّن الخطأ.';
      case _Entry.review:
        return 'يقترح عليك آيات حان وقت مراجعتها بحسب ثبات حفظك لها.';
    }
  }

  Widget _entryTabs() {
    Widget tab(String label, _Entry e) => Expanded(
        child: OrnateTab(
            label: label,
            selected: _entry == e,
            onTap: () => setState(() => _entry = e)));
    return Row(
      textDirection: TextDirection.rtl,
      children: [
        tab('تلقين', _Entry.talqeen),
        const SizedBox(width: 6),
        tab('تسميع', _Entry.tasmee),
        const SizedBox(width: 6),
        tab('مراجعة', _Entry.review)
      ],
    );
  }

  Widget _box(String title, Widget child) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: QuranUiColors.cardFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: QuranUiColors.cardBorder, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              textDirection: TextDirection.rtl,
              style: QuranUiText.title
                  .copyWith(fontSize: 18, color: QuranUiColors.purple)),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  // ----- النطاق -----
  Widget _rangeBox(List<Surah> surahs) {
    return _box(
      'النطاق',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RangeRow(
            label: 'من',
            surahs: surahs,
            surah: _fromSurah,
            ayah: _fromAyah,
            ayahCount: _ayahCount(surahs, _fromSurah),
            onSurah: (v) => setState(() {
              _fromSurah = v;
              _fromAyah = _fromAyah.clamp(1, _ayahCount(surahs, v));
            }),
            onAyah: (v) => setState(() => _fromAyah = v),
          ),
          const SizedBox(height: 8),
          _RangeRow(
            label: 'إلى',
            surahs: surahs,
            surah: _toSurah,
            ayah: _toAyah,
            ayahCount: _ayahCount(surahs, _toSurah),
            onSurah: (v) => setState(() {
              _toSurah = v;
              _toAyah = _toAyah.clamp(1, _ayahCount(surahs, v));
            }),
            onAyah: (v) => setState(() => _toAyah = v),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: GestureDetector(
              onTap: surahs.isEmpty ? null : () => _useLastRead(surahs),
              child: Text('من آخر موضع قرأتُه',
                  style: QuranUiText.label.copyWith(
                      fontSize: 14,
                      color: QuranUiColors.goldDark,
                      decoration: TextDecoration.underline)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _reviewBox(
      ({AyahRef from, AyahRef to})? suggestion, List<Surah> surahs) {
    String name(int s) {
      for (final x in surahs) {
        if (x.number == s) return x.name;
      }
      return '$s';
    }

    return _box(
      'مراجعة اليوم',
      Text(
        suggestion == null
            ? 'لا توجد آيات مستحقة للمراجعة الآن. تظهر هنا آيات حفظتَها بالتلقين أو سمّعتَها بعد مرور مدة مراجعتها.'
            : 'سورة ${name(suggestion.from.surah)} من الآية ${toEasternArabicDigits(suggestion.from.ayah)} إلى ${suggestion.to.surah == suggestion.from.surah ? '' : 'سورة ${name(suggestion.to.surah)} '}الآية ${toEasternArabicDigits(suggestion.to.ayah)}',
        textDirection: TextDirection.rtl,
        style: QuranUiText.body,
      ),
    );
  }

  Widget _progressBox(int learned, int due) {
    return _box(
      'تقدّمك',
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        textDirection: TextDirection.rtl,
        children: [
          _stat('آيات محفوظة', learned),
          _stat('مستحقة للمراجعة', due),
        ],
      ),
    );
  }

  Widget _stat(String label, int value) => Column(
        children: [
          Text(toEasternArabicDigits(value),
              style: QuranUiText.title.copyWith(fontSize: 26)),
          Text(label, style: QuranUiText.label.copyWith(fontSize: 13)),
        ],
      );

  // ----- الخيارات -----
  Widget _optionsBox(TasmeeSettings s) {
    final notifier = ref.read(tasmeeSettingsProvider.notifier);
    Widget chip(String label, bool selected, VoidCallback onTap) =>
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? QuranUiColors.purple : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: QuranUiColors.gold, width: 1.4),
            ),
            child: Text(label,
                style: QuranUiText.label.copyWith(
                    fontSize: 14,
                    color: selected ? QuranUiColors.ivory : QuranUiColors.ink)),
          ),
        );
    Widget stepper(int value, int min, int max, ValueChanged<int> onChanged) =>
        Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.rtl,
          children: [
            IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: value > min ? () => onChanged(value - 1) : null,
                icon: const Icon(Icons.remove_circle_outline_rounded)),
            Text(toEasternArabicDigits(value),
                style: QuranUiText.title.copyWith(fontSize: 18)),
            IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: value < max ? () => onChanged(value + 1) : null,
                icon: const Icon(Icons.add_circle_outline_rounded)),
          ],
        );
    Widget line(String label, Widget control) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(textDirection: TextDirection.rtl, children: [
            Expanded(
                child: Text(label,
                    textDirection: TextDirection.rtl,
                    style: QuranUiText.label.copyWith(fontSize: 14))),
            control
          ]),
        );

    final sheikhs = [
      for (final r in kReciters)
        if (r.id.startsWith('husary')) r
    ];
    return _box(
      'خيارات',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line(
            'الصرامة',
            Wrap(spacing: 6, children: [
              chip(
                  'متساهل',
                  s.strictness == Strictness.lenient,
                  () => notifier.update(
                      (c) => c.copyWith(strictness: Strictness.lenient))),
              chip(
                  'متوسط',
                  s.strictness == Strictness.normal,
                  () => notifier.update(
                      (c) => c.copyWith(strictness: Strictness.normal))),
              chip(
                  'صارم',
                  s.strictness == Strictness.strict,
                  () => notifier.update(
                      (c) => c.copyWith(strictness: Strictness.strict))),
              chip(
                  'حرفي',
                  s.strictness == Strictness.literal,
                  () => notifier.update(
                      (c) => c.copyWith(strictness: Strictness.literal))),
            ]),
          ),
          if (_entry == _Entry.talqeen)
            line(
                'مرات التكرار لتثبيت الآية',
                stepper(
                    s.talqeenRepeats,
                    1,
                    10,
                    (v) =>
                        notifier.update((c) => c.copyWith(talqeenRepeats: v)))),
          if (_entry != _Entry.talqeen) ...[
            line(
                'يلقّنني بعد (ثانية صمت)',
                stepper(
                    s.hesitationSeconds,
                    3,
                    20,
                    (v) => notifier
                        .update((c) => c.copyWith(hesitationSeconds: v)))),
            line(
                'إظهار نص الآيات أثناء التسميع',
                Switch(
                    value: _showText,
                    onChanged: (v) => setState(() => _showText = v))),
            line(
                'يقاطعني المعلّم عند الخطأ',
                Switch(
                    value: s.interruptOnMistake,
                    onChanged: (v) => notifier
                        .update((c) => c.copyWith(interruptOnMistake: v)))),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'التعرف محلي عبر نموذج قرآني (تنزيل أول مرة نحو 35 MiB، ثم يعمل بلا اتصال).',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.right,
            ),
          ),
          const SizedBox(height: 4),
          Text('تلاوة الشيخ',
              textDirection: TextDirection.rtl,
              style: QuranUiText.label.copyWith(fontSize: 14)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.end,
            children: [
              for (final r in sheikhs)
                chip(r.name, s.sheikhId == r.id,
                    () => notifier.update((c) => c.copyWith(sheikhId: r.id)))
            ],
          ),
        ],
      ),
    );
  }

  // ----- تجهيز الصوت دون إنترنت -----
  Widget _prepareBox(List<Surah> surahs) {
    return _box(
      'العمل دون إنترنت',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'محرك التسميع يعمل محليًا بعد تنزيل النموذج أول مرة (نحو 35 MiB). لا يُرسل صوتك إلى أي خادم. يشمل تنزيل النطاق صوت الشيخ وتسجيل الحصري المعلّم للتصحيحات القصيرة.',
            textDirection: TextDirection.rtl,
            style: QuranUiText.label.copyWith(
                fontSize: 13, color: QuranUiColors.mutedInk, height: 1.5),
          ),
          const SizedBox(height: 8),
          if (_preparing) ...[
            LinearProgressIndicator(
                value: _prepTotal == 0 ? null : _prepDone / _prepTotal,
                color: QuranUiColors.purple,
                backgroundColor: QuranUiColors.parchment),
            const SizedBox(height: 4),
            Row(
              textDirection: TextDirection.rtl,
              children: [
                Text(
                    '${toEasternArabicDigits(_prepDone)} / ${toEasternArabicDigits(_prepTotal)}',
                    style: QuranUiText.label),
                const Spacer(),
                GestureDetector(
                    onTap: () => setState(() => _cancelPrepare = true),
                    child: Text('إلغاء',
                        style: QuranUiText.label
                            .copyWith(color: HalaqaColors.wrong))),
              ],
            ),
          ] else ...[
            Center(
                child: SizedBox(
                    width: 210,
                    child: OrnateTab(
                        label: 'تحميل صوت النطاق والتصحيحات',
                        selected: false,
                        onTap: () => _prepareOffline(surahs)))),
            if (_prepMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_prepMessage!,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: QuranUiText.label
                        .copyWith(fontSize: 13, color: QuranUiColors.goldDark)),
              ),
          ],
        ],
      ),
    );
  }
}

/// صف اختيار (سورة، آية) بقائمتين منسدلتين
class _RangeRow extends StatelessWidget {
  final String label;
  final List<Surah> surahs;
  final int surah;
  final int ayah;
  final int ayahCount;
  final ValueChanged<int> onSurah;
  final ValueChanged<int> onAyah;

  const _RangeRow({
    required this.label,
    required this.surahs,
    required this.surah,
    required this.ayah,
    required this.ayahCount,
    required this.onSurah,
    required this.onAyah,
  });

  Widget _dropdown<T>(
      T value, List<DropdownMenuItem<T>> items, ValueChanged<T> onChanged) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: QuranUiColors.gold, width: 1.4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          items: items,
          dropdownColor: const Color(0xFFF3E4CC),
          style: const TextStyle(
              fontFamily: QuranUiText.fontUi,
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: QuranUiColors.ink),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      textDirection: TextDirection.rtl,
      children: [
        SizedBox(
            width: 34,
            child:
                Text(label, style: QuranUiText.label.copyWith(fontSize: 15))),
        Expanded(
          flex: 5,
          child: surahs.isEmpty
              ? const SizedBox(height: 42)
              : _dropdown<int>(
                  surah,
                  [
                    for (final s in surahs)
                      DropdownMenuItem(
                          value: s.number,
                          child: Text(s.name, textDirection: TextDirection.rtl))
                  ],
                  onSurah),
        ),
        const SizedBox(width: 8),
        Text('الآية', style: QuranUiText.label.copyWith(fontSize: 15)),
        const SizedBox(width: 6),
        Expanded(
          flex: 3,
          child: _dropdown<int>(
              ayah.clamp(1, ayahCount),
              [
                for (var i = 1; i <= ayahCount; i++)
                  DropdownMenuItem(value: i, child: Text('$i'))
              ],
              onAyah),
        ),
      ],
    );
  }
}
