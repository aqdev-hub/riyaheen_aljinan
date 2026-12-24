import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/quran_design/quran_design.dart' show toEasternArabicDigits;
import '../../core/tajweed_colors.dart';
import '../../core/ui/ornate_components.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../../data/static/khatm_dua_text.dart';
import '../../data/static/tajweed_rules_info.dart';
import '../riverpod/quran_providers.dart';

// ============================================================
// 1) قائمة إجراءات الآية (15 زرًا دائريًا)
// ============================================================
class AyahAction {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;
  final String? disabledMessage;
  const AyahAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
    this.disabledMessage,
  });
}

class AyahActionsMenu extends StatelessWidget {
  final List<AyahAction> actions;
  final void Function(String message) onDisabled;
  const AyahActionsMenu({super.key, required this.actions, required this.onDisabled});

  @override
  Widget build(BuildContext context) {
    final width = math.min(MediaQuery.sizeOf(context).width - 24, 430.0);
    return SizedBox(
      width: width,
      child: ParchmentDialog(
        child: GridView.count(
          crossAxisCount: 5,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 2,
          childAspectRatio: 0.70,
          padding: EdgeInsets.zero,
          children: [
            for (final a in actions)
              OrnateRoundButton(
                icon: a.icon,
                label: a.label,
                enabled: a.enabled,
                onTap: a.onTap,
                onDisabledTap: () => onDisabled(a.disabledMessage ?? 'هذه الميزة غير متاحة بعد'),
                diameter: math.min(52.0, (width - 60) / 5 - 4),
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// 2) نافذة اختيار لون الخلفية (11 لونًا + تخصيص)
// ============================================================
Future<void> showBackgroundPickerDialog(BuildContext context) {
  return showOrnateDialog<void>(context, builder: (_) => const _BackgroundPicker());
}

class _BackgroundPicker extends ConsumerStatefulWidget {
  const _BackgroundPicker();

  @override
  ConsumerState<_BackgroundPicker> createState() => _BackgroundPickerState();
}

class _BackgroundPickerState extends ConsumerState<_BackgroundPicker> {
  bool _custom = false;
  double _h = 40, _s = 0.12, _v = 0.98;

  Color get _customColor => HSVColor.fromAHSV(1, _h, _s, _v).toColor();

  void _apply(Color c) {
    ref.read(quranSettingsProvider.notifier).setPageBackgroundColor(c.toARGB32());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final width = math.min(MediaQuery.sizeOf(context).width - 28, 420.0);
    final current = ref.watch(quranSettingsProvider).pageBackgroundColorValue;

    return SizedBox(
      width: width,
      child: PurplePaletteDialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              textDirection: TextDirection.rtl,
              children: [
                const SizedBox(width: 38),
                Expanded(
                  child: Text(
                    _custom ? 'تخصيص اللون' : 'لون الخلفية',
                    textAlign: TextAlign.center,
                    style: QuranUiText.title.copyWith(color: QuranUiColors.goldLight, fontSize: 22),
                  ),
                ),
                OrnateCloseButton(onTap: () => Navigator.of(context).pop(), size: 36),
              ],
            ),
            const SizedBox(height: 10),
            if (!_custom) _grid(current) else _customPanel(),
          ],
        ),
      ),
    );
  }

  Widget _grid(int current) {
    const options = QuranPageBackgrounds.options;
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 4,
      childAspectRatio: 0.82,
      padding: EdgeInsets.zero,
      children: [
        for (final o in options)
          _swatch(label: o.name, color: o.color, selected: o.color.toARGB32() == current, onTap: () => _apply(o.color)),
        _customSwatch(),
      ],
    );
  }

  Widget _swatch({required String label, required Color color, required bool selected, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: selected ? QuranUiColors.gold : Colors.white70, width: selected ? 3.2 : 1.2),
            ),
            child: selected ? const Icon(Icons.check_rounded, color: QuranUiColors.purple, size: 26) : null,
          ),
          const SizedBox(height: 4),
          Text(label, style: QuranUiText.label.copyWith(color: QuranUiColors.goldLight, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _customSwatch() {
    return GestureDetector(
      onTap: () => setState(() => _custom = true),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF2B7A9B), width: 1.6),
            ),
            child: const Icon(Icons.add_rounded, color: Color(0xFF2B7A9B), size: 32),
          ),
          const SizedBox(height: 4),
          Text('تخصيص', style: QuranUiText.label.copyWith(color: QuranUiColors.goldLight, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _customPanel() {
    Widget slider(String name, double value, double max, ValueChanged<double> onChanged) {
      return Row(
        textDirection: TextDirection.rtl,
        children: [
          SizedBox(width: 62, child: Text(name, style: QuranUiText.label.copyWith(color: QuranUiColors.goldLight))),
          Expanded(
            child: Slider(
              value: value,
              max: max,
              activeColor: QuranUiColors.gold,
              inactiveColor: Colors.white24,
              onChanged: (v) => setState(() => onChanged(v)),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(color: _customColor, shape: BoxShape.circle, border: Border.all(color: QuranUiColors.gold, width: 2.5)),
        ),
        slider('الدرجة', _h, 360, (v) => _h = v),
        slider('الإشباع', _s, 1, (v) => _s = v),
        slider('السطوع', _v, 1, (v) => _v = v),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          textDirection: TextDirection.rtl,
          children: [
            SizedBox(width: 120, child: OrnateTab(label: 'تطبيق', selected: true, onTap: () => _apply(_customColor))),
            SizedBox(width: 120, child: OrnateTab(label: 'رجوع', selected: false, onTap: () => setState(() => _custom = false))),
          ],
        ),
      ],
    );
  }
}

// ============================================================
// 3) نافذة دعاء ختم القرآن (النص منفصل في data/static)
// ============================================================
Future<void> showKhatmDuaDialog(BuildContext context) {
  return showOrnateDialog<void>(context, builder: (_) => const _KhatmDua());
}

class _KhatmDua extends StatelessWidget {
  const _KhatmDua();

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = math.min(size.width - 16, 460.0);
    final height = math.min(size.height * 0.84, 760.0);
    return SizedBox(
      width: width,
      height: height,
      child: ParchmentPage(
        lantern: true,
        child: Column(
          children: [
            Row(
              textDirection: TextDirection.rtl,
              children: [
                const SizedBox(width: 38),
                Expanded(child: Text(khatmDuaTitle, textAlign: TextAlign.center, style: QuranUiText.title.copyWith(fontSize: 21))),
                OrnateCloseButton(onTap: () => Navigator.of(context).pop(), size: 36),
              ],
            ),
            const SizedBox(height: 6),
            Expanded(
              child: Scrollbar(
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  itemCount: khatmDuaParagraphs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 14),
                  itemBuilder: (_, i) => Text(
                    khatmDuaParagraphs[i],
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.justify,
                    style: QuranUiText.body.copyWith(fontSize: 19.5, height: 2.0, color: const Color(0xFF3B1F4F)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// 4) اختيار مقدار الورد
// ============================================================
Future<void> showWirdPickerDialog(BuildContext context, {required bool hasQuarterData}) {
  return showOrnateDialog<void>(context, builder: (_) => _WirdPicker(hasQuarterData: hasQuarterData));
}

class _WirdPicker extends ConsumerStatefulWidget {
  final bool hasQuarterData;
  const _WirdPicker({required this.hasQuarterData});

  @override
  ConsumerState<_WirdPicker> createState() => _WirdPickerState();
}

class _WirdPickerState extends ConsumerState<_WirdPicker> {
  late String _unit;
  late int _pages;

  @override
  void initState() {
    super.initState();
    final s = ref.read(quranSettingsProvider);
    _unit = s.wirdUnit;
    _pages = s.wirdPages;
  }

  @override
  Widget build(BuildContext context) {
    final width = math.min(MediaQuery.sizeOf(context).width - 28, 400.0);
    final q = widget.hasQuarterData;
    final options = <(String, String, bool)>[
      ('quarter', 'ربع حزب', q),
      ('half', 'نصف حزب', q),
      ('hizb', 'حزب', q),
      ('juz', 'جزء', true),
      ('pages', 'عدد من الصفحات', true),
      ('none', 'بلا ورد', true),
    ];
    return SizedBox(
      width: width,
      child: ParchmentDialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              textDirection: TextDirection.rtl,
              children: [
                const SizedBox(width: 36),
                const Expanded(child: Text('الورد اليومي', textAlign: TextAlign.center, style: QuranUiText.title)),
                OrnateCloseButton(onTap: () => Navigator.of(context).pop(), size: 34),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final (key, label, enabled) in options)
                  Opacity(
                    opacity: enabled ? 1 : 0.4,
                    child: SizedBox(
                      width: 110,
                      child: OrnateTab(label: label, selected: _unit == key, onTap: enabled ? () => setState(() => _unit = key) : () {}),
                    ),
                  ),
              ],
            ),
            if (!q)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('خيارات الحزب تحتاج بيانات الأرباع (quran-data.xml) في قاعدة البيانات',
                    textAlign: TextAlign.center, style: QuranUiText.label.copyWith(fontSize: 11, color: QuranUiColors.goldDark)),
              ),
            if (_unit == 'pages')
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                textDirection: TextDirection.rtl,
                children: [
                  IconButton(onPressed: () => setState(() => _pages = math.max(1, _pages - 1)), icon: const Icon(Icons.remove_circle_outline_rounded)),
                  Text('${toEasternArabicDigits(_pages)} صفحة', style: QuranUiText.title.copyWith(fontSize: 18)),
                  IconButton(onPressed: () => setState(() => _pages = math.min(60, _pages + 1)), icon: const Icon(Icons.add_circle_outline_rounded)),
                ],
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: 130,
              child: OrnateTab(
                label: 'حفظ',
                selected: true,
                onTap: () {
                  ref.read(quranSettingsProvider.notifier).setWird(_unit, pages: _pages);
                  Navigator.of(context).pop();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// 5) اختيار لون حكم تجويدي
// ============================================================
Future<void> showTajweedColorPicker(BuildContext context, {required String ruleKey}) {
  return showOrnateDialog<void>(context, builder: (_) => _TajweedColorPicker(ruleKey: ruleKey));
}

/// نسبة التباين (WCAG) بين لونين: تُستخدم للتنبيه إلى ألوان يصعب قراءتها
double contrastRatio(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final la = lum(a), lb = lum(b);
  final hi = math.max(la, lb), lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

class _TajweedColorPicker extends ConsumerStatefulWidget {
  final String ruleKey;
  const _TajweedColorPicker({required this.ruleKey});

  @override
  ConsumerState<_TajweedColorPicker> createState() => _TajweedColorPickerState();
}

class _TajweedColorPickerState extends ConsumerState<_TajweedColorPicker> {
  static const _presets = <int>[
    0xFFE53935, 0xFFD81B60, 0xFF8E24AA, 0xFF5E35B1, 0xFF3949AB, 0xFF1E88E5, 0xFF039BE5, 0xFF00ACC1,
    0xFF00897B, 0xFF43A047, 0xFF7CB342, 0xFFC0CA33, 0xFFFDD835, 0xFFFFB300, 0xFFFB8C00, 0xFFF4511E,
    0xFF6D4C41, 0xFF757575, 0xFF000000, 0xFF1B5E20,
  ];

  late Color _color;
  late double _h, _s, _v;

  @override
  void initState() {
    super.initState();
    _color = ref.read(quranSettingsProvider).tajweedColors[widget.ruleKey] ?? TajweedColors.colorFor(widget.ruleKey);
    _syncHsv();
  }

  void _syncHsv() {
    final hsv = HSVColor.fromColor(_color);
    _h = hsv.hue;
    _s = hsv.saturation;
    _v = hsv.value;
  }

  void _setFromHsv() => _color = HSVColor.fromAHSV(1, _h, _s, _v).toColor();

  @override
  Widget build(BuildContext context) {
    final info = tajweedRules.firstWhere((r) => r.key == widget.ruleKey);
    final settings = ref.watch(quranSettingsProvider);
    final bg = Color(settings.pageBackgroundColorValue);
    final low = contrastRatio(_color, bg) < 2.0;
    final width = math.min(MediaQuery.sizeOf(context).width - 28, 420.0);
    final defaultColor = TajweedColors.colorFor(widget.ruleKey);

    return SizedBox(
      width: width,
      child: ParchmentDialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              textDirection: TextDirection.rtl,
              children: [
                const SizedBox(width: 34),
                Expanded(child: Text('لون: ${info.title}', textAlign: TextAlign.center, style: QuranUiText.title.copyWith(fontSize: 19))),
                OrnateCloseButton(onTap: () => Navigator.of(context).pop(), size: 34),
              ],
            ),
            const SizedBox(height: 8),
            // معاينة على خلفية المصحف الحالية
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: QuranUiColors.cardBorder)),
              child: Text('بِسْمِ ٱللَّهِ', textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: TextStyle(fontFamily: QuranUiText.fontQuran, fontSize: 30, color: _color)),
            ),
            if (low)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('تنبيه: قد يصعب قراءة هذا اللون على خلفية المصحف الحالية', textAlign: TextAlign.center, style: QuranUiText.label.copyWith(fontSize: 12, color: const Color(0xFFB26A00))),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              alignment: WrapAlignment.center,
              children: [
                for (final p in _presets)
                  GestureDetector(
                    onTap: () => setState(() {
                      _color = Color(p);
                      _syncHsv();
                    }),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Color(p),
                        shape: BoxShape.circle,
                        border: Border.all(color: _color.toARGB32() == p ? QuranUiColors.gold : Colors.black26, width: _color.toARGB32() == p ? 3 : 1),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            _slider('الدرجة', _h, 360, (v) => _h = v),
            _slider('الإشباع', _s, 1, (v) => _s = v),
            _slider('السطوع', _v, 1, (v) => _v = v),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              textDirection: TextDirection.rtl,
              children: [
                Expanded(
                  child: OrnateTab(
                    label: 'تطبيق',
                    selected: true,
                    onTap: () {
                      ref.read(quranSettingsProvider.notifier).setTajweedColor(widget.ruleKey, _color);
                      Navigator.of(context).pop();
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: OrnateTab(
                    label: 'الافتراضي',
                    selected: false,
                    onTap: () => setState(() {
                      _color = defaultColor;
                      _syncHsv();
                    }),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider(String name, double value, double max, void Function(double) assign) {
    return Row(
      textDirection: TextDirection.rtl,
      children: [
        SizedBox(width: 58, child: Text(name, style: QuranUiText.label)),
        Expanded(
          child: Slider(
            value: value.clamp(0.0, max).toDouble(),
            max: max,
            activeColor: _color,
            onChanged: (v) => setState(() {
              assign(v);
              _setFromHsv();
            }),
          ),
        ),
      ],
    );
  }
}
