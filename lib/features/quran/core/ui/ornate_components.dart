import 'package:flutter/material.dart';

import '../arabic_search.dart';
import 'digits.dart';
import 'band_frame.dart';
import 'ornate_frame.dart';
import 'quran_ui_assets.dart';
import 'quran_ui_tokens.dart';

// ============================================================
// خلفية الصفحة البنفسجية + الورقة الداخلية
// ============================================================
class OrnatePageBackground extends StatelessWidget {
  final Widget child;
  const OrnatePageBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: QuranUiColors.purpleDeep),
        Image.asset(QuranUiAssets.purpleBackground, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
        child,
      ],
    );
  }
}

/// ورقة عاجية بإطار ذهبي وزهور (إطار الصفحات الكاملة: تفسير، بحث، فهرس، دعاء).
/// صارت غلافًا رفيعًا فوق [OrnateFrame] الموحَّد؛ التوقيع القديم باقٍ كما هو
/// وأُضيفت خيارات اختيارية فقط ([lantern] و[silhouette] و[topGem]).
class ParchmentPage extends StatelessWidget {
  final Widget child;
  final bool expand;

  /// فانوس معلّق في الزاوية العلوية اليمنى (للتفسير والبحث والدعاء)
  final bool lantern;

  /// قباب ومآذن باهتة خلف أعلى الورقة
  final bool silhouette;

  /// الجوهرة المركزية على الحافة العلوية
  final bool topGem;

  const ParchmentPage({
    super.key,
    required this.child,
    this.expand = true,
    this.lantern = false,
    this.silhouette = true,
    this.topGem = true,
  });

  @override
  Widget build(BuildContext context) {
    return OrnateFrame(
      expand: expand,
      lantern: lantern,
      silhouette: silhouette,
      topGem: topGem,
      contentPadding: const EdgeInsets.fromLTRB(28, 24, 28, 40),
      child: child,
    );
  }
}

/// نافذة عاجية صغيرة (قائمة الآية، نوافذ الإعدادات) بالإطار الموحَّد نفسه
class ParchmentDialog extends StatelessWidget {
  final Widget child;
  const ParchmentDialog({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return OrnateFrame(
      floralWidth: 44,
      topGem: true,
      contentPadding: const EdgeInsets.fromLTRB(30, 34, 30, 34),
      child: child,
    );
  }
}

/// نافذة بنفسجية (اختيار لون الخلفية)
class PurplePaletteDialog extends StatelessWidget {
  final Widget child;
  const PurplePaletteDialog({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return BandFrame(
      asset: QuranUiAssets.colorPalettePanel,
      topBand: 170,
      bottomBand: 150,
      insets: const EdgeInsets.fromLTRB(78, 150, 78, 150),
      child: child,
    );
  }
}

// ============================================================
// أزرار
// ============================================================
class OrnateCloseButton extends StatelessWidget {
  final VoidCallback onTap;
  final double size;
  const OrnateCloseButton({super.key, required this.onTap, this.size = 38});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'إغلاق',
      child: GestureDetector(
        onTap: onTap,
        child: Image.asset(QuranUiAssets.closeButton, width: size, height: size, filterQuality: FilterQuality.medium),
      ),
    );
  }
}

/// زر دائري بنفسجي بإطار ذهبي وأيقونة وتسمية. [enabled] = false يعرضه باهتًا
/// وينفّذ [onDisabledTap] (لنخبر المستخدم أن الميزة غير متاحة) بدل الإيحاء بعمله.
class OrnateRoundButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;
  final VoidCallback? onDisabledTap;
  final double diameter;

  const OrnateRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
    this.onDisabledTap,
    this.diameter = 52,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : onDisabledTap,
        child: Opacity(
          opacity: enabled ? 1 : 0.38,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: diameter,
                height: diameter,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Image.asset(QuranUiAssets.roundButton, width: diameter, height: diameter, filterQuality: FilterQuality.medium),
                    Icon(icon, size: diameter * 0.46, color: QuranUiColors.goldLight),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: QuranUiText.label.copyWith(fontSize: 11.5, height: 1.15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// تبويب (الميسر / ابن كثير / البغوي، الكل / السورة الحالية ...)
///
/// [height] و[fontSize] اختياريان: عند غيابهما يبقى الشكل الافتراضي (نسبة الصورة
/// الأصلية وخط 15)، وعند تمريرهما يُثبَّت ارتفاع التبويب ويُغيَّر حجم خطه
/// (للتبويبات المدمجة في الفهارس وشاشة شرح التجويد).
class OrnateTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double? height;
  final double? fontSize;
  const OrnateTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.height,
    this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final body = Container(
      decoration: BoxDecoration(
        image: DecorationImage(
          image: AssetImage(selected ? QuranUiAssets.tabSelected : QuranUiAssets.tabNormal),
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
        ),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: QuranUiText.label.copyWith(
            fontSize: fontSize ?? 15,
            color: selected ? QuranUiColors.ivory : QuranUiColors.purple,
          ),
        ),
      ),
    );
    return GestureDetector(
      onTap: onTap,
      child: height == null
          ? AspectRatio(aspectRatio: QuranUiAssets.tabRatio, child: body)
          : SizedBox(height: height, width: double.infinity, child: body),
    );
  }
}

/// ترويسة الصفحات الكاملة: [child] (العنوان عادةً) في المنتصف وزر إغلاق مزخرف
/// عند الطرف. [onClose] افتراضيًا يغلق الصفحة، و[showClose] = false يخفي الزر.
class OrnatePageHeader extends StatelessWidget {
  final Widget child;
  final VoidCallback? onClose;
  final bool showClose;
  const OrnatePageHeader({super.key, required this.child, this.onClose, this.showClose = true});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          const SizedBox(width: 38),
          Expanded(child: Center(child: child)),
          if (showClose)
            OrnateCloseButton(onTap: onClose ?? () => Navigator.of(context).maybePop(), size: 36)
          else
            const SizedBox(width: 36),
        ],
      ),
    );
  }
}

/// عنوان الشاشة على هيئة كبسولة بنفسجية (مثل «بحث» في المرجع)
class OrnateTitlePill extends StatelessWidget {
  final String title;
  const OrnateTitlePill({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      child: AspectRatio(
        aspectRatio: QuranUiAssets.tabRatio,
        child: Container(
          decoration: const BoxDecoration(
            image: DecorationImage(image: AssetImage(QuranUiAssets.tabSelected), fit: BoxFit.fill),
          ),
          alignment: Alignment.center,
          child: Text(title, style: QuranUiText.title.copyWith(fontSize: 21, color: QuranUiColors.ivory)),
        ),
      ),
    );
  }
}

// ============================================================
// حقل البحث
// ============================================================
class OrnateSearchField extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSearch;
  final String hint;
  const OrnateSearchField({super.key, required this.controller, required this.onSearch, this.hint = 'ابحث في القرآن...'});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: QuranUiAssets.searchFieldRatio,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          return Stack(
            children: [
              Positioned.fill(
                child: Image.asset(QuranUiAssets.searchField, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
              ),
              // زر العدسة (الدائرة على يسار الصورة)
              Positioned(
                left: w * 0.015,
                top: 0,
                bottom: 0,
                width: w * 0.17,
                child: Semantics(
                  button: true,
                  label: 'بحث',
                  child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onSearch),
                ),
              ),
              Positioned(
                left: w * 0.20,
                right: w * 0.05,
                top: 0,
                bottom: 0,
                child: Center(
                  child: TextField(
                    controller: controller,
                    textDirection: TextDirection.rtl,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => onSearch(),
                    style: const TextStyle(fontFamily: QuranUiText.fontUi, fontSize: 19, color: QuranUiColors.ink),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: hint,
                      hintStyle: TextStyle(fontFamily: QuranUiText.fontUi, fontSize: 16, color: QuranUiColors.ink.withValues(alpha: 0.45)),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================
// شريط اسم السورة (فيروزي وأبيض) + علامة الآية
// ============================================================
class SurahTitleBanner extends StatelessWidget {
  final String surahName;
  const SurahTitleBanner({super.key, required this.surahName});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: QuranUiAssets.surahBannerRatio,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final h = c.maxHeight;
          return Stack(
            children: [
              Positioned.fill(
                child: Image.asset(QuranUiAssets.surahBanner, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
              ),
              Positioned(
                left: w * QuranUiAssets.bannerPlateStart,
                width: w * QuranUiAssets.bannerPlateWidth,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: w * 0.012),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'سورة $surahName',
                        style: TextStyle(
                          fontFamily: QuranUiText.fontUi,
                          fontSize: h * 0.40,
                          fontWeight: FontWeight.bold,
                          color: QuranUiColors.inkBlue,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// علامة نهاية الآية: ميدالية v5 الزخرفية (الأصل صورة شفافة) + رقم بأرقام هندية
/// كنص حي. [bookmarked] يضيف حلقة ذهبية؛ التحديد يُظهره تظليل السطر الأزرق
/// (لا العلامة نفسها). الصورة تُعرض بـ contain داخل مربع [size] فلا يتغير عرض
/// العلامة في السطر ولا تخطيط الصفحة المطبوعة.
class AyahMarker extends StatelessWidget {
  static const double horizontalPadding = 4;

  final int number;
  final double size;
  final bool bookmarked;
  const AyahMarker({super.key, required this.number, required this.size, this.bookmarked = false});

  @override
  Widget build(BuildContext context) {
    final digits = toEasternArabicDigits(number);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: horizontalPadding / 2),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Image.asset(
              QuranUiAssets.ayahMedallion,
              width: size,
              height: size,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
            ),
            if (bookmarked)
              Container(
                width: size * 0.9,
                height: size * 0.9,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: QuranUiColors.gold, width: size * 0.07)),
              ),
            SizedBox(
              width: size * 0.5,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  digits,
                  style: TextStyle(
                    fontFamily: QuranUiText.fontUi,
                    fontSize: size * 0.40,
                    fontWeight: FontWeight.bold,
                    height: 1.0,
                    color: QuranUiColors.inkBlue,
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

/// دائرة رقم الآية في البطاقات (بنفسجي بحلقة ذهبية) — لبطاقات التفسير والبحث
class AyahNumberDisc extends StatelessWidget {
  final int number;
  final double size;
  const AyahNumberDisc({super.key, required this.number, this.size = 38});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(colors: [Color(0xFF5B2A80), Color(0xFF2A1040)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: QuranUiColors.gold, width: 2),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3, offset: Offset(0, 1))],
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            toEasternArabicDigits(number),
            style: const TextStyle(fontFamily: QuranUiText.fontUi, fontSize: 16, fontWeight: FontWeight.bold, color: QuranUiColors.ivory, height: 1.0),
          ),
        ),
      ),
    );
  }
}

/// أيقونة مكية/مدنية: الكعبة وحدها للمكي، والقبة الخضراء والمئذنة للمدني.
/// التصنيف نفسه يأتي دائمًا من بيانات السورة؛ الصورة توضيحية فقط ولها تسمية دلالية.
class RevelationBadge extends StatelessWidget {
  final bool isMeccan;
  final double size;
  const RevelationBadge({super.key, required this.isMeccan, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      isMeccan ? QuranUiAssets.kaabaBadge : QuranUiAssets.greenDomeBadge,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: isMeccan ? 'مكية' : 'مدنية',
    );
  }
}

/// فاصل ذهبي مرصّع (v5: divider_simple_jeweled)
class GoldDivider extends StatelessWidget {
  final double width;
  const GoldDivider({super.key, this.width = 220});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: width,
        child: AspectRatio(
          aspectRatio: 410 / 81,
          child: Image.asset(QuranUiAssets.dividerSimple, fit: BoxFit.contain, filterQuality: FilterQuality.medium, excludeFromSemantics: true),
        ),
      ),
    );
  }
}

// ============================================================
// بطاقة آية (تفسير / بحث): إطار مزدوج ذهبي، آية، محتوى، أزرار
// ============================================================
class VerseCard extends StatelessWidget {
  final int? number;
  final String verseText;

  /// عبارة البحث لتمييز مواضعها داخل الآية (اختياري؛ لا يغيّر النص نفسه)
  final String? highlightQuery;
  final List<Widget> body;
  final List<Widget> actions;
  final VoidCallback? onTap;

  const VerseCard({
    super.key,
    required this.verseText,
    this.number,
    this.highlightQuery,
    this.body = const [],
    this.actions = const [],
    this.onTap,
  });

  static const TextStyle _verseStyle =
      TextStyle(fontFamily: QuranUiText.fontQuran, fontSize: 21, height: 1.9, color: QuranUiColors.ink, fontWeight: FontWeight.bold);

  TextSpan _verseSpan() {
    final q = highlightQuery;
    final matches = (q == null || q.trim().isEmpty) ? const <(int, int)>[] : findArabicMatches(verseText, q);
    if (matches.isEmpty) return TextSpan(text: verseText, style: _verseStyle);
    final spans = <TextSpan>[];
    var pos = 0;
    for (final (start, end) in matches) {
      if (start < pos) continue;
      if (start > pos) spans.add(TextSpan(text: verseText.substring(pos, start)));
      spans.add(TextSpan(text: verseText.substring(start, end), style: const TextStyle(backgroundColor: QuranUiColors.searchHighlight)));
      pos = end;
    }
    if (pos < verseText.length) spans.add(TextSpan(text: verseText.substring(pos)));
    return TextSpan(style: _verseStyle, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final content = Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: QuranUiColors.cardBorder, width: 1.2),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: QuranUiColors.cardFill,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: QuranUiColors.cardBorder.withValues(alpha: 0.55), width: 0.8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              textDirection: TextDirection.rtl,
              children: [
                if (number != null) ...[
                  AyahNumberDisc(number: number!),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text.rich(
                    _verseSpan(),
                    textDirection: TextDirection.rtl,
                  ),
                ),
              ],
            ),
            ...body,
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(textDirection: TextDirection.rtl, children: [for (final a in actions) Padding(padding: const EdgeInsetsDirectional.only(end: 10), child: a)]),
            ],
          ],
        ),
      ),
    );
    return onTap == null ? content : GestureDetector(onTap: onTap, child: content);
  }
}

/// زر دائري صغير بنفسجي ذهبي لبطاقات التفسير (نسخ / مشاركة)
class MiniRoundAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const MiniRoundAction({super.key, required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(colors: [Color(0xFF5B2A80), Color(0xFF2A1040)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            border: Border.all(color: QuranUiColors.gold, width: 1.6),
          ),
          child: Icon(icon, size: 17, color: QuranUiColors.goldLight),
        ),
      ),
    );
  }
}

// ============================================================
// لوحة المعلومات السفلية
// ============================================================
class InfoCellData {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  const InfoCellData({required this.icon, required this.label, required this.value, this.onTap});
}

/// لوحة المعلومات السفلية بالإطار الموحَّد نفسه: الزهور السفلية الأغنى عند
/// الزوايا، والخانات نصوص حية مستقلة (لا نص داخل أي صورة).
class BottomInfoPanel extends StatelessWidget {
  final List<InfoCellData> cells;
  const BottomInfoPanel({super.key, required this.cells});

  @override
  Widget build(BuildContext context) {
    final rows = <List<InfoCellData>>[];
    for (var i = 0; i < cells.length; i += 3) {
      rows.add(cells.sublist(i, i + 3 > cells.length ? cells.length : i + 3));
    }
    return OrnateFrame(
      radius: 20,
      floralWidth: 40,
      contentPadding: const EdgeInsets.fromLTRB(44, 12, 44, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                textDirection: TextDirection.rtl,
                children: [
                  for (var i = 0; i < 3; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: i < r.length ? _Cell(data: r[i]) : const SizedBox.shrink(),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final InfoCellData data;
  const _Cell({required this.data});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: data.onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: QuranUiColors.cardBorder.withValues(alpha: 0.6), width: 0.9),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              textDirection: TextDirection.rtl,
              children: [
                Icon(data.icon, size: 14, color: QuranUiColors.goldDark),
                const SizedBox(width: 4),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(data.label, style: QuranUiText.label.copyWith(fontSize: 12, color: QuranUiColors.goldDark)),
                  ),
                ),
              ],
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(data.value, style: QuranUiText.label.copyWith(fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }
}

/// يعرض نافذة وسطية بحاجز يُغلقها بالضغط خارجها
Future<T?> showOrnateDialog<T>(BuildContext context, {required WidgetBuilder builder}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'إغلاق',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (ctx, _, __) => Material(type: MaterialType.transparency, child: SafeArea(child: Center(child: builder(ctx)))),
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
      child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)), child: child),
    ),
  );
}
