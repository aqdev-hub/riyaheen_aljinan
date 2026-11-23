import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ui/band_frame.dart';
import '../ui/ornate_components.dart';
import '../ui/quran_ui_assets.dart';
import '../ui/quran_ui_tokens.dart';

export '../ui/digits.dart';

/// ألوان متبقية من التصميم السابق (تُستخدم لعناصر التحكم الصغيرة وقائمة الدخول)
class QuranDesignColors {
  QuranDesignColors._();

  static const Color ribbonTeal = Color(0xFF0E6B6F);
  static const Color navyMenuBg = Color(0xFF0F2A43);
  static const Color navyMenuBorder = Color(0xFF29ABE2);
}

/// لفافة منبثقة من الأسفل (معنى الآية، الفهرس، سبب النزول...) داخل الإطار
/// العاجي الموحَّد نفسه المستخدم في بقية النوافذ.
class OrnateScrollSheet extends StatelessWidget {
  final String title;

  /// يبني محتوى اللفافة؛ يجب أن يستخدم [ScrollController] الممرَّر لقائمته
  /// القابلة للتمرير كي يعمل سحب اللفافة وتمرير المحتوى معًا
  final Widget Function(BuildContext context, ScrollController controller) builder;
  final double initialChildSize;
  final double minChildSize;
  final double maxChildSize;

  const OrnateScrollSheet({
    super.key,
    required this.title,
    required this.builder,
    this.initialChildSize = 0.62,
    this.minChildSize = 0.35,
    this.maxChildSize = 0.94,
  });

  static Future<T?> show<T>(
    BuildContext context, {
    required String title,
    required Widget Function(BuildContext context, ScrollController controller) builder,
    double initialChildSize = 0.62,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OrnateScrollSheet(title: title, initialChildSize: initialChildSize, builder: builder),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: initialChildSize,
      minChildSize: minChildSize,
      maxChildSize: maxChildSize,
      expand: false,
      builder: (context, scrollController) {
        return BandFrame(
          asset: QuranUiAssets.parchmentDialogFrame,
          topBand: 150,
          bottomBand: 150,
          insets: const EdgeInsets.fromLTRB(62, 125, 62, 125),
          expand: true,
          child: Column(
            children: [
              Row(
                textDirection: TextDirection.rtl,
                children: [
                  const SizedBox(width: 34),
                  Expanded(child: Text(title, textAlign: TextAlign.center, style: QuranUiText.title)),
                  OrnateCloseButton(onTap: () => Navigator.of(context).maybePop(), size: 34),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(child: builder(context, scrollController)),
            ],
          ),
        );
      },
    );
  }
}

/// إطار حواري (Dialog) عاجي بعنوان وأزرار — لنافذة «ضبط» وما يشبهها
class OrnateDialogFrame extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget> actions;

  const OrnateDialogFrame({super.key, required this.title, required this.child, this.actions = const []});

  static Future<T?> show<T>(
    BuildContext context, {
    required String title,
    required Widget child,
    List<Widget> actions = const [],
  }) {
    return showOrnateDialog<T>(
      context,
      builder: (_) => OrnateDialogFrame(title: title, actions: actions, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width - 28).clamp(280.0, 420.0);
    final maxH = MediaQuery.sizeOf(context).height * 0.86;
    return SizedBox(
      width: width,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: ParchmentDialog(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                textDirection: TextDirection.rtl,
                children: [
                  const SizedBox(width: 34),
                  Expanded(child: Text(title, textAlign: TextAlign.center, style: QuranUiText.title)),
                  OrnateCloseButton(onTap: () => Navigator.of(context).maybePop(), size: 34),
                ],
              ),
              Flexible(child: SingleChildScrollView(child: child)),
              if (actions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: actions),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// زر بيضاوي ملوّن (حفظ / رجوع) داخل نوافذ الإعدادات
class OrnateButton extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;

  const OrnateButton({super.key, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          width: 110,
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: QuranUiColors.gold.withValues(alpha: 0.8), width: 1.2),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: QuranUiText.fontUi, fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// قائمة الدخول الأولى لقسم القرآن — بالهوية الموحّدة نفسها (إطار بنفسجي
/// ذهبي مزخرف + أزرار كبسولية ذهبية) بدل القائمة الكحلية القديمة.
class NavyMenuSheet extends StatelessWidget {
  final String title;
  final List<NavyMenuItem> items;

  const NavyMenuSheet({super.key, required this.title, required this.items});

  static Future<void> show(BuildContext context, {required String title, required List<NavyMenuItem> items}) {
    return showOrnateDialog<void>(
      context,
      builder: (_) => NavyMenuSheet(title: title, items: items),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = math.min(MediaQuery.sizeOf(context).width - 32, 360.0);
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
                    title,
                    textAlign: TextAlign.center,
                    style: QuranUiText.title.copyWith(color: QuranUiColors.goldLight, fontSize: 22),
                  ),
                ),
                OrnateCloseButton(onTap: () => Navigator.of(context).maybePop(), size: 36),
              ],
            ),
            const SizedBox(height: 12),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SizedBox(
                  width: 230,
                  child: OrnateTab(
                    label: item.label,
                    selected: true,
                    onTap: () {
                      Navigator.of(context).maybePop();
                      item.onTap();
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class NavyMenuItem {
  final String label;
  final VoidCallback onTap;
  const NavyMenuItem({required this.label, required this.onTap});
}

/// أيقونة "مكية" — كعبة مبسّطة (مكعب أسود بحزام ذهبي)
class KaabaIcon extends StatelessWidget {
  final double size;
  const KaabaIcon({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _KaabaPainter()));
}

class _KaabaPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(size.width * 0.08, size.height * 0.1, size.width * 0.84, size.height * 0.8);
    canvas.drawRect(rect, Paint()..color = const Color(0xFF1A1A1A));
    final beltRect = Rect.fromLTWH(rect.left, rect.top + rect.height * 0.35, rect.width, rect.height * 0.16);
    canvas.drawRect(beltRect, Paint()..color = const Color(0xFFD4A843));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// أيقونة "مدنية" — قبة خضراء مبسّطة
class MedinanDomeIcon extends StatelessWidget {
  final double size;
  const MedinanDomeIcon({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _DomePainter()));
}

class _DomePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF2E7D32);
    final domeRect = Rect.fromLTWH(size.width * 0.15, size.height * 0.1, size.width * 0.7, size.height * 0.6);
    canvas.drawArc(domeRect, 3.14159265, 3.14159265, true, paint);
    canvas.drawRect(Rect.fromLTWH(size.width * 0.1, size.height * 0.55, size.width * 0.8, size.height * 0.35), paint);
    canvas.drawCircle(Offset(size.width / 2, size.height * 0.08), size.width * 0.06, Paint()..color = const Color(0xFFD4A843));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
