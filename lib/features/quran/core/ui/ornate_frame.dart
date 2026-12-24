import 'package:flutter/material.dart';

import 'quran_ui_assets.dart';
import 'quran_ui_tokens.dart';

/// أي مجموعات زهور الزوايا تُعرض داخل الإطار
enum OrnateFloralSet { none, top, bottom, all }

/// لون حافة الإطار الخارجية: ذهبية (الشاشات) أو بنفسجية ملكية (لوحة الاستماع)
enum OrnateRim { gold, purple }

/// الإطار العاجي الذهبي الموحَّد لكل شاشات القرآن ونوافذه ولوحاته
/// (المطبوع والتفسير والبحث والفهارس والحوارات ولوحة المعلومات والاستماع).
///
/// الحد والورق العاجي يُرسمان بالكود فلا يتمدد أي أصل رسومي ولا تتشوه
/// الزخارف مهما كان الحجم. الزخارف (الزهور، الفانوس، القباب، الجوهرة) صور
/// شفافة مستقلة تُرسم خلف المحتوى وتتجاهل اللمس (Decorative فقط)، والمحتوى
/// وحده هو ما يتمرر: الإطار نفسه ثابت.
///
/// - [expand] = true: يملأ المساحة المتاحة (شاشات كاملة).
/// - [expand] = false: يأخذ ارتفاع محتواه (نوافذ ولوحات).
/// - [lantern] = true: فانوس في الزاوية العلوية اليمنى بدل زهرتها، داخل
///   هامش المحتوى فلا يحجب نصًا.
/// - [twinLanterns] = true: فانوسان متقابلان بجانب زهرتي الأعلى (صفحة إدارة
///   الملفات)؛ العنوان يُوضع بينهما.
/// - [silhouetteBottom] = true: القباب خلف أسفل الإطار بدل أعلاه.
/// - [rim] = بنفسجي لإطار لوحة الاستماع مع خط ذهبي داخلي.
class OrnateFrame extends StatelessWidget {
  final Widget child;
  final bool expand;
  final EdgeInsets contentPadding;
  final double radius;
  final OrnateFloralSet florals;
  final double floralWidth;
  final bool silhouette;
  final bool silhouetteBottom;
  final bool topGem;
  final bool bottomGem;
  final bool lantern;
  final bool twinLanterns;
  final OrnateRim rim;

  const OrnateFrame({
    super.key,
    required this.child,
    this.expand = false,
    this.contentPadding = const EdgeInsets.fromLTRB(28, 26, 28, 40),
    this.radius = 24,
    this.florals = OrnateFloralSet.all,
    this.floralWidth = 58,
    this.silhouette = false,
    this.silhouetteBottom = false,
    this.topGem = false,
    this.bottomGem = false,
    this.lantern = false,
    this.twinLanterns = false,
    this.rim = OrnateRim.gold,
  });

  @override
  Widget build(BuildContext context) {
    if (!expand) return _framed(tight: false);
    return LayoutBuilder(
      builder: (context, c) {
        final boxW = c.hasBoundedWidth ? c.maxWidth : MediaQuery.sizeOf(context).width;
        final bounded = c.hasBoundedHeight;
        return SizedBox(
          width: boxW,
          height: bounded ? c.maxHeight : null,
          child: _framed(tight: bounded),
        );
      },
    );
  }

  Widget _gem({required double top, required bool atBottom}) {
    final image = IgnorePointer(
      child: Center(
        child: Image.asset(
          QuranUiAssets.goldPurpleMedallion,
          width: 34,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
      ),
    );
    return atBottom
        ? Positioned(bottom: top, left: 0, right: 0, child: image)
        : Positioned(top: top, left: 0, right: 0, child: image);
  }

  Widget _framed({required bool tight}) {
    return Stack(
      clipBehavior: Clip.none,
      fit: tight ? StackFit.expand : StackFit.loose,
      children: [
        _surface(tight: tight),
        if (topGem) _gem(top: -9, atBottom: false),
        if (bottomGem) _gem(top: -9, atBottom: true),
      ],
    );
  }

  Widget _surface({required bool tight}) {
    final purple = rim == OrnateRim.purple;
    final border = purple ? 7.0 : 3.5;
    final rimColors = purple
        ? const [QuranUiColors.purple, QuranUiColors.purpleDeep, QuranUiColors.purple]
        : const [
            QuranUiColors.frameGoldLight,
            QuranUiColors.gold,
            QuranUiColors.frameGoldDark,
            QuranUiColors.gold,
            QuranUiColors.frameGoldLight,
          ];
    return Container(
      padding: EdgeInsets.all(border),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(colors: rimColors, begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - border),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [QuranUiColors.paperTop, QuranUiColors.paperBottom],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Stack(
            fit: tight ? StackFit.expand : StackFit.loose,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: _OrnamentLayer(
                    radius: radius,
                    florals: florals,
                    floralWidth: floralWidth,
                    silhouette: silhouette,
                    silhouetteBottom: silhouetteBottom,
                    lantern: lantern,
                    twinLanterns: twinLanterns,
                    goldInnerLine: purple,
                  ),
                ),
              ),
              Padding(padding: contentPadding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// طبقة الزخارف خلف المحتوى: خط ذهبي داخلي رفيع، قباب باهتة، زهور، فوانيس.
class _OrnamentLayer extends StatelessWidget {
  final double radius;
  final OrnateFloralSet florals;
  final double floralWidth;
  final bool silhouette;
  final bool silhouetteBottom;
  final bool lantern;
  final bool twinLanterns;
  final bool goldInnerLine;

  const _OrnamentLayer({
    required this.radius,
    required this.florals,
    required this.floralWidth,
    required this.silhouette,
    required this.silhouetteBottom,
    required this.lantern,
    required this.twinLanterns,
    required this.goldInnerLine,
  });

  static const double _lanternWidth = 26;
  static const double _twinLanternWidth = 34;

  Widget _image(String asset, {double? width, BoxFit fit = BoxFit.contain}) {
    return Image.asset(
      asset,
      width: width,
      fit: fit,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }

  Widget _silhouette() {
    return Center(
      child: FractionallySizedBox(
        widthFactor: 0.82,
        child: Opacity(opacity: 0.14, child: _image(QuranUiAssets.mosqueSilhouette, fit: BoxFit.fitWidth)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showTop = florals == OrnateFloralSet.top || florals == OrnateFloralSet.all;
    final showBottom = florals == OrnateFloralSet.bottom || florals == OrnateFloralSet.all;
    final w = floralWidth;
    final bottomW = floralWidth * 1.08; // التشكيلة السفلية أغنى وأكبر قليلًا
    final inset = w * 0.06;
    final singleLantern = lantern && !twinLanterns;
    final twinOffset = w * 0.62;

    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius - 8),
                border: Border.all(
                  color: QuranUiColors.gold.withValues(alpha: goldInnerLine ? 0.9 : 0.5),
                  width: goldInnerLine ? 1.4 : 0.8,
                ),
              ),
            ),
          ),
        ),
        if (silhouette && !silhouetteBottom) Positioned(top: 18, left: 0, right: 0, child: _silhouette()),
        if (silhouette && silhouetteBottom) Positioned(bottom: 18, left: 0, right: 0, child: _silhouette()),
        if (showTop) Positioned(top: -inset, left: -inset, child: _image(QuranUiAssets.floralTopLeft, width: w)),
        if (showTop && !singleLantern) Positioned(top: -inset, right: -inset, child: _image(QuranUiAssets.floralTopRight, width: w)),
        if (singleLantern) Positioned(top: 0, right: 8, child: _image(QuranUiAssets.lanternHanging, width: _lanternWidth)),
        if (twinLanterns) ...[
          Positioned(top: 0, left: twinOffset, child: _image(QuranUiAssets.lanternHanging, width: _twinLanternWidth)),
          Positioned(top: 0, right: twinOffset, child: _image(QuranUiAssets.lanternHanging, width: _twinLanternWidth)),
        ],
        if (showBottom) Positioned(bottom: -inset, left: -inset, child: _image(QuranUiAssets.floralBottomLeft, width: bottomW)),
        if (showBottom) Positioned(bottom: -inset, right: -inset, child: _image(QuranUiAssets.floralBottomRight, width: bottomW)),
      ],
    );
  }
}
