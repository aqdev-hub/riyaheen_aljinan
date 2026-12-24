import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/quran_design/quran_design.dart' show OrnateButton, OrnateDialogFrame;
import '../../core/ui/ornate_frame.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../../domain/audio/audio_logic.dart';
import '../../domain/entities/reciter.dart';
import '../../domain/entities/surah.dart';
import '../../domain/entities/tafsir.dart' show AyahRef;
import '../pages/downloads_manager_page.dart';
import '../riverpod/audio_providers.dart';
import '../riverpod/quran_providers.dart';

/// يفتح لوحة الاستماع من الأسفل. [start] = الآية المحددة في القارئ (نقطة البدء
/// حين لا تكون هناك تلاوة جارية). «إخفاء» يغلق اللوحة وتستمر التلاوة؛
/// «إغلاق» يوقف التلاوة ويغلق اللوحة.
Future<void> showAudioPanel(BuildContext context, {required AyahRef start}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black26,
    builder: (_) => AudioPanel(start: start),
  );
}

const Color _kMenuBg = Color(0xFFF3E4CC);
const Color _kChipSelected = Color(0xFFE9DDC8);

class AudioPanel extends ConsumerStatefulWidget {
  final AyahRef start;
  const AudioPanel({super.key, required this.start});

  @override
  ConsumerState<AudioPanel> createState() => _AudioPanelState();
}

class _AudioPanelState extends ConsumerState<AudioPanel> {
  QuranAudioSettingsNotifier get _settings => ref.read(quranAudioSettingsProvider.notifier);

  Future<void> _close() async {
    await ref.read(quranAudioProvider.notifier).stop();
    if (mounted) Navigator.of(context).pop();
  }

  void _onPlay(QuranAudioState audio) {
    final engine = ref.read(quranAudioProvider.notifier);
    if (audio.active) {
      engine.togglePause();
    } else {
      engine.playFrom(widget.start.surah, widget.start.ayah);
    }
  }

  Future<bool> _confirm(String title, String message, String yes) async {
    final result = await OrnateDialogFrame.show<bool>(
      context,
      title: title,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(message, textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: QuranUiText.body),
      ),
      actions: [
        OrnateButton(label: 'إلغاء', color: const Color(0xFFB71C1C), onTap: () => Navigator.of(context).pop(false)),
        OrnateButton(label: yes, color: QuranUiColors.purple, onTap: () => Navigator.of(context).pop(true)),
      ],
    );
    return result ?? false;
  }

  Future<void> _downloadCurrentSurah(QuranAudioState audio, List<Surah> surahs) async {
    final surahNumber = audio.surah ?? widget.start.surah;
    Surah? surah;
    for (final s in surahs) {
      if (s.number == surahNumber) surah = s;
    }
    final name = surah?.name ?? '$surahNumber';
    final count = surah?.ayahCount;
    final reciter = reciterById(ref.read(quranAudioSettingsProvider).reciterId);
    final ok = await _confirm(
      'تحميل السورة',
      'سيتم تحميل سورة $name${count == null ? '' : ' ($count آية)'} بصوت ${reciter.name} لتُشغَّل دون إنترنت.\nقد يستهلك هذا بيانات الجوال.',
      'تحميل',
    );
    if (!ok || !mounted) return;
    await ref.read(audioDownloadProvider.notifier).downloadSurah(surahNumber);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(quranAudioSettingsProvider);
    final audio = ref.watch(quranAudioProvider);
    final download = ref.watch(audioDownloadProvider);
    final surahs = ref.watch(surahListProvider).value ?? const <Surah>[];
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(4, 0, 4, bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: OrnateFrame(
          rim: OrnateRim.purple,
          radius: 30,
          floralWidth: 52,
          silhouette: true,
          silhouetteBottom: true,
          topGem: true,
          bottomGem: true,
          contentPadding: const EdgeInsets.fromLTRB(22, 28, 22, 46),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _reciterRow(settings),
                const SizedBox(height: 18),
                _modeRow(settings),
                const SizedBox(height: 14),
                _controlsRow(audio, surahs),
                _statusLine(audio, surahs, download),
                const SizedBox(height: 10),
                Center(
                  child: _ManageFilesButton(
                    onTap: () => Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(builder: (_) => const DownloadsManagerPage()),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _groupToggle(settings),
                if (settings.groupEnabled) ..._groupSection(settings, audio, surahs),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===== الصف الأول: القارئ + إخفاء + إغلاق =====
  Widget _reciterRow(QuranAudioSettings s) {
    return Row(
      textDirection: TextDirection.rtl,
      children: [
        Text('اسم القارئ', style: QuranUiText.title.copyWith(fontSize: 19, color: QuranUiColors.goldDark)),
        const SizedBox(width: 10),
        Expanded(
          child: _PanelDropdown<String>(
            value: s.reciterId,
            filled: false,
            items: [for (final r in kReciters) _Item(r.id, r.name)],
            onChanged: (id) => _settings.update((cur) => cur.copyWith(reciterId: id)),
          ),
        ),
        const SizedBox(width: 8),
        _CircleButton(icon: Icons.visibility_off_outlined, ghost: true, size: 40, tooltip: 'إخفاء اللوحة', onTap: () => Navigator.of(context).pop()),
        const SizedBox(width: 6),
        _CircleButton(icon: Icons.close_rounded, size: 40, tooltip: 'إغلاق وإيقاف التلاوة', onTap: _close),
      ],
    );
  }

  // ===== طريقة التلاوة + الانتظار =====
  Widget _modeRow(QuranAudioSettings s) {
    Widget chip(String label, AudioRepeatMode mode) {
      final selected = s.mode == mode;
      return GestureDetector(
        onTap: () => _settings.update((cur) => cur.copyWith(mode: mode)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? _kChipSelected : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? QuranUiColors.cardBorder : Colors.transparent, width: 1.2),
          ),
          child: Text(label, style: QuranUiText.label.copyWith(fontSize: 16, color: QuranUiColors.ink)),
        ),
      );
    }

    Widget bar() => Container(width: 1.5, height: 20, color: QuranUiColors.gold);

    return Wrap(
      textDirection: TextDirection.rtl,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 8,
      children: [
        chip('مرة واحدة', AudioRepeatMode.once),
        bar(),
        chip('تكرار الآية', AudioRepeatMode.repeatAyah),
        bar(),
        chip('الآية التالية', AudioRepeatMode.nextAyah),
        bar(),
        Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.rtl,
          children: [
            Text('إنتظار بين الآيات', style: QuranUiText.label.copyWith(fontSize: 16)),
            const SizedBox(width: 6),
            _NumField(value: s.waitSeconds, min: 0, max: 60, onChanged: (v) => _settings.update((cur) => cur.copyWith(waitSeconds: v))),
            const SizedBox(width: 6),
            Text('ثانية', style: QuranUiText.label.copyWith(fontSize: 16)),
          ],
        ),
      ],
    );
  }

  // ===== أزرار التحكم =====
  Widget _controlsRow(QuranAudioState audio, List<Surah> surahs) {
    final engine = ref.read(quranAudioProvider.notifier);
    final downloading = ref.watch(audioDownloadProvider).active;
    final IconData playIcon = audio.active && !audio.paused ? Icons.pause_rounded : Icons.play_arrow_rounded;
    return Row(
      textDirection: TextDirection.ltr,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _CircleButton(
          icon: Icons.download_rounded,
          size: 46,
          tooltip: 'تحميل السورة للاستماع دون إنترنت',
          onTap: downloading ? null : () => _downloadCurrentSurah(audio, surahs),
        ),
        const SizedBox(width: 26),
        _CircleButton(icon: Icons.fast_rewind_rounded, ghost: true, size: 46, tooltip: 'الآية السابقة', onTap: audio.surah == null ? null : engine.previous),
        const SizedBox(width: 20),
        _CircleButton(
          icon: playIcon,
          size: 72,
          tooltip: audio.active && !audio.paused ? 'إيقاف مؤقت' : 'تشغيل',
          busy: audio.loading && !audio.paused,
          onTap: () => _onPlay(audio),
        ),
        const SizedBox(width: 20),
        _CircleButton(icon: Icons.fast_forward_rounded, ghost: true, size: 46, tooltip: 'الآية التالية', onTap: audio.surah == null ? null : engine.next),
      ],
    );
  }

  Widget _statusLine(QuranAudioState audio, List<Surah> surahs, AudioDownloadState download) {
    final lines = <Widget>[];
    if (audio.surah != null && (audio.active || audio.error != null)) {
      String name = '${audio.surah}';
      for (final s in surahs) {
        if (s.number == audio.surah) name = s.name;
      }
      final stateLabel = audio.paused
          ? 'متوقف مؤقتًا'
          : audio.waiting
              ? 'انتظار بين الآيات'
              : audio.loading
                  ? 'جارٍ التحميل'
                  : 'تلاوة';
      lines.add(Text('$stateLabel: سورة $name - آية ${audio.ayah}', textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: QuranUiText.label.copyWith(fontSize: 14, color: QuranUiColors.purple)));
    }
    if (audio.error != null) {
      lines.add(Text(audio.error!, textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: QuranUiText.label.copyWith(fontSize: 13, color: const Color(0xFFB71C1C), height: 1.5)));
    }
    if (download.active) {
      lines.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          textDirection: TextDirection.rtl,
          children: [
            Expanded(
              child: LinearProgressIndicator(
                value: download.total == 0 ? null : download.done / download.total,
                color: QuranUiColors.purple,
                backgroundColor: QuranUiColors.parchment,
              ),
            ),
            const SizedBox(width: 8),
            Text('${download.done}/${download.total}', style: QuranUiText.label),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => ref.read(audioDownloadProvider.notifier).cancel(),
              child: Text('إلغاء', style: QuranUiText.label.copyWith(color: const Color(0xFFB71C1C), fontSize: 14)),
            ),
          ],
        ),
      ));
    } else if (download.message != null) {
      lines.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: GestureDetector(
          onTap: () => ref.read(audioDownloadProvider.notifier).clearMessage(),
          child: Text(download.message!, textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: QuranUiText.label.copyWith(fontSize: 13, color: QuranUiColors.goldDark, height: 1.5)),
        ),
      ));
    }
    if (lines.isEmpty) return const SizedBox(height: 4);
    return Padding(padding: const EdgeInsets.only(top: 10), child: Column(children: lines));
  }

  // ===== تخصيص مجموعة =====
  Widget _groupToggle(QuranAudioSettings s) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _settings.update((cur) => cur.copyWith(groupEnabled: !cur.groupEnabled)),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: QuranUiColors.goldDark, width: 1.6),
            ),
            child: s.groupEnabled ? const Icon(Icons.check_rounded, color: QuranUiColors.purple, size: 24) : null,
          ),
          const SizedBox(width: 10),
          Text('تخصيص مجموعة', style: QuranUiText.title.copyWith(fontSize: 24, color: QuranUiColors.purple)),
        ],
      ),
    );
  }

  List<Widget> _groupSection(QuranAudioSettings s, QuranAudioState audio, List<Surah> surahs) {
    final fromCount = _ayahCount(surahs, s.fromSurah);
    final toCount = _ayahCount(surahs, s.toSurah);
    final engine = ref.read(quranAudioProvider.notifier);
    final downloading = ref.watch(audioDownloadProvider).active;

    Widget field(String before, int value, int max, String after, ValueChanged<int> onChanged, {int min = 1}) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(before, style: QuranUiText.label.copyWith(fontSize: 16)),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.rtl,
            children: [
              _NumField(value: value, min: min, max: max, onChanged: onChanged),
              const SizedBox(width: 6),
              Text(after, style: QuranUiText.label.copyWith(fontSize: 16)),
            ],
          ),
        ],
      );
    }

    return [
      const SizedBox(height: 12),
      _GroupRangeBar(
        label: 'من سورة',
        surahs: surahs,
        surah: s.fromSurah,
        ayah: s.fromAyah,
        ayahCount: fromCount,
        onSurah: (v) => _settings.update((c) => c.copyWith(fromSurah: v, fromAyah: clampInt(c.fromAyah, 1, _ayahCount(surahs, v)))),
        onAyah: (v) => _settings.update((c) => c.copyWith(fromAyah: v)),
      ),
      const SizedBox(height: 10),
      _GroupRangeBar(
        label: 'إلى سورة',
        surahs: surahs,
        surah: s.toSurah,
        ayah: s.toAyah,
        ayahCount: toCount,
        onSurah: (v) => _settings.update((c) => c.copyWith(toSurah: v, toAyah: clampInt(c.toAyah, 1, _ayahCount(surahs, v)))),
        onAyah: (v) => _settings.update((c) => c.copyWith(toAyah: v)),
      ),
      if (!s.groupValid)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('نهاية المجموعة قبل بدايتها', textAlign: TextAlign.center, style: QuranUiText.label.copyWith(color: const Color(0xFFB71C1C))),
        ),
      const SizedBox(height: 14),
      Row(
        textDirection: TextDirection.rtl,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          field('تكرار الآية', s.ayahRepeat, 99, 'مرات', (v) => _settings.update((c) => c.copyWith(ayahRepeat: v))),
          field('تكرار المجموعة', s.groupRepeat, 99, 'مرات', (v) => _settings.update((c) => c.copyWith(groupRepeat: v))),
          field('إنتظار بين الآيات', s.groupWaitSeconds, 60, 'ثانية', (v) => _settings.update((c) => c.copyWith(groupWaitSeconds: v)), min: 0),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        textDirection: TextDirection.ltr,
        children: [
          _CircleButton(
            icon: Icons.download_rounded,
            size: 46,
            tooltip: 'تحميل آيات المجموعة',
            onTap: (!s.groupValid || downloading) ? null : () => ref.read(audioDownloadProvider.notifier).downloadRange(s.groupFrom, s.groupTo),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: _PlayGroupButton(
              label: audio.active ? 'إيقاف' : 'تشغيل',
              enabled: s.groupValid || audio.active,
              onTap: () => audio.active ? engine.stop() : engine.playGroup(),
            ),
          ),
        ],
      ),
    ];
  }

  int _ayahCount(List<Surah> surahs, int surah) {
    for (final s in surahs) {
      if (s.number == surah) return s.ayahCount;
    }
    return 286;
  }
}

// ============================================================
// مكونات اللوحة
// ============================================================
class _Item<T> {
  final T value;
  final String label;
  const _Item(this.value, this.label);
}

/// قائمة منسدلة: [filled] = كبسولة بنفسجية بنص عاجي، وإلا كبسولة عاجية ذهبية
class _PanelDropdown<T> extends StatelessWidget {
  final T value;
  final List<_Item<T>> items;
  final ValueChanged<T> onChanged;
  final bool filled;

  const _PanelDropdown({required this.value, required this.items, required this.onChanged, required this.filled});

  @override
  Widget build(BuildContext context) {
    final textColor = filled ? QuranUiColors.ivory : QuranUiColors.ink;
    final style = TextStyle(fontFamily: QuranUiText.fontUi, fontSize: 19, fontWeight: FontWeight.bold, color: textColor);
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: filled ? null : QuranUiColors.cardFill,
        gradient: filled ? const LinearGradient(colors: [QuranUiColors.purple, QuranUiColors.purpleDeep], begin: Alignment.topCenter, end: Alignment.bottomCenter) : null,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: QuranUiColors.gold, width: 1.6),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          dropdownColor: _kMenuBg,
          iconEnabledColor: textColor,
          borderRadius: BorderRadius.circular(12),
          style: style.copyWith(color: QuranUiColors.ink),
          selectedItemBuilder: (_) => [
            for (final i in items) Center(child: Text(i.label, style: style, overflow: TextOverflow.ellipsis)),
          ],
          items: [
            for (final i in items) DropdownMenuItem<T>(value: i.value, child: Text(i.label, textDirection: TextDirection.rtl)),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

class _GroupRangeBar extends StatelessWidget {
  final String label;
  final List<Surah> surahs;
  final int surah;
  final int ayah;
  final int ayahCount;
  final ValueChanged<int> onSurah;
  final ValueChanged<int> onAyah;

  const _GroupRangeBar({
    required this.label,
    required this.surahs,
    required this.surah,
    required this.ayah,
    required this.ayahCount,
    required this.onSurah,
    required this.onAyah,
  });

  @override
  Widget build(BuildContext context) {
    final labelStyle = QuranUiText.label.copyWith(fontSize: 17, color: QuranUiColors.ivory);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [QuranUiColors.purple, QuranUiColors.purpleDeep], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: QuranUiColors.gold, width: 1.8),
      ),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          Text(label, style: labelStyle),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: surahs.isEmpty
                ? const SizedBox(height: 46)
                : _PanelDropdown<int>(
                    value: surah,
                    filled: true,
                    items: [for (final s in surahs) _Item(s.number, s.name)],
                    onChanged: onSurah,
                  ),
          ),
          const SizedBox(width: 8),
          Text('الآية', style: labelStyle),
          const SizedBox(width: 6),
          Expanded(
            flex: 3,
            child: _PanelDropdown<int>(
              value: clampInt(ayah, 1, ayahCount),
              filled: true,
              items: [for (var i = 1; i <= ayahCount; i++) _Item(i, '$i')],
              onChanged: onAyah,
            ),
          ),
        ],
      ),
    );
  }
}

/// حقل رقمي صغير (كبسولة ذهبية). يقصّ القيمة إلى [min, max] ولا يعيد كتابة
/// النص أثناء الكتابة كي لا يقفز المؤشر.
class _NumField extends StatefulWidget {
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  const _NumField({required this.value, required this.min, required this.max, required this.onChanged});

  @override
  State<_NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<_NumField> {
  late final TextEditingController _controller = TextEditingController(text: '${widget.value}');
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _normalize();
    });
  }

  @override
  void didUpdateWidget(covariant _NumField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && _controller.text != '${widget.value}') {
      _controller.text = '${widget.value}';
    }
  }

  void _normalize() {
    final parsed = int.tryParse(_controller.text);
    final value = clampInt(parsed ?? widget.min, widget.min, widget.max);
    _controller.text = '$value';
    if (value != widget.value) widget.onChanged(value);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 62,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: QuranUiColors.cardFill,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: QuranUiColors.gold, width: 1.6),
      ),
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
        onChanged: (text) {
          final parsed = int.tryParse(text);
          if (parsed != null) widget.onChanged(clampInt(parsed, widget.min, widget.max));
        },
        onSubmitted: (_) => _normalize(),
        style: const TextStyle(fontFamily: QuranUiText.fontUi, fontSize: 20, fontWeight: FontWeight.bold, color: QuranUiColors.ink),
        decoration: const InputDecoration(isCollapsed: true, border: InputBorder.none),
      ),
    );
  }
}

/// زر دائري: [ghost] = عاجي بأيقونة بنفسجية، وإلا بنفسجي بأيقونة عاجية.
/// [onTap] = null يعطّله بشكل باهت (مثل «السابق» حين لا توجد تلاوة).
class _CircleButton extends StatelessWidget {
  final IconData icon;
  final double size;
  final bool ghost;
  final bool busy;
  final String tooltip;
  final VoidCallback? onTap;

  const _CircleButton({
    required this.icon,
    required this.size,
    required this.tooltip,
    required this.onTap,
    this.ghost = false,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = ghost ? QuranUiColors.purple : QuranUiColors.ivory;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.4 : 1,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: ghost
                  ? const LinearGradient(colors: [QuranUiColors.paperTop, QuranUiColors.paperBottom], begin: Alignment.topCenter, end: Alignment.bottomCenter)
                  : const LinearGradient(colors: [QuranUiColors.purple, QuranUiColors.purpleDeep], begin: Alignment.topCenter, end: Alignment.bottomCenter),
              border: Border.all(color: QuranUiColors.gold, width: size > 60 ? 3 : 2),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))],
            ),
            child: busy
                ? Padding(
                    padding: EdgeInsets.all(size * 0.28),
                    child: CircularProgressIndicator(strokeWidth: 3, color: iconColor),
                  )
                : Icon(icon, color: iconColor, size: size * 0.55),
          ),
        ),
      ),
    );
  }
}

class _ManageFilesButton extends StatelessWidget {
  final VoidCallback onTap;
  const _ManageFilesButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 10),
        decoration: BoxDecoration(
          color: QuranUiColors.cardFill,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: QuranUiColors.gold, width: 1.8),
          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 3, offset: Offset(0, 2))],
        ),
        child: Text('إدارة الملفات المحملة', style: QuranUiText.title.copyWith(fontSize: 21, color: QuranUiColors.goldDark)),
      ),
    );
  }
}

class _PlayGroupButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  const _PlayGroupButton({required this.label, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [QuranUiColors.purple, QuranUiColors.purpleDeep], begin: Alignment.topCenter, end: Alignment.bottomCenter),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: QuranUiColors.gold, width: 2),
          ),
          child: Center(child: Text(label, style: QuranUiText.title.copyWith(fontSize: 24, color: QuranUiColors.ivory))),
        ),
      ),
    );
  }
}
