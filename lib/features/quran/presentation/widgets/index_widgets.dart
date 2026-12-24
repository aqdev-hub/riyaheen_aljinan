import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ui/arabic_ordinals.dart';
import '../../core/ui/ornate_components.dart';
import '../../core/ui/quran_ui_assets.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../../core/ui/tajweed_text_utils.dart';
import '../../domain/entities/surah.dart';
import '../../domain/entities/tafsir.dart' show AyahRef;
import '../riverpod/index_providers.dart';
import '../riverpod/quran_providers.dart';

/// صيغة الأرقام في الفهرس (الأرقام الغربية كما في الصورة المرجعية).
/// لتحويلها إلى هندية بدّل جسم الدالة إلى toEasternArabicDigits(n).
String formatIndexNumber(int n) => n.toString();

// ============================================================
// جوهرة جانبية + كبسولة/بطاقة ذهبية مزدوجة الحد
// ============================================================
class IndexGem extends StatelessWidget {
  final double size;
  const IndexGem({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      QuranUiAssets.goldPurpleMedallion,
      width: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }
}

/// حاوية كبسولية (أو بطاقة بنصف قطر أصغر) بحد ذهبي مزدوج وجواهر على الطرفين.
/// [gems] = false تُخفي الجوهرة اليمنى فتبقى اليسرى فقط (بطاقات الأحزاب).
class IndexCapsule extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool bothGems;
  final Gradient? fill;

  const IndexCapsule({
    super.key,
    required this.child,
    this.radius = 40,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    this.bothGems = true,
    this.fill,
  });

  static const double _gemSpace = 14;

  @override
  Widget build(BuildContext context) {
    final body = Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          colors: [QuranUiColors.frameGoldLight, QuranUiColors.gold, QuranUiColors.frameGoldDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius - 2.5),
          gradient: fill ?? const LinearGradient(colors: [QuranUiColors.cardFill, QuranUiColors.cardFill]),
          border: Border.all(color: QuranUiColors.cardBorder.withValues(alpha: 0.55), width: 0.8),
        ),
        child: child,
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: _gemSpace), child: body),
        const Positioned(left: 0, top: 0, bottom: 0, child: Center(child: IndexGem())),
        if (bothGems) const Positioned(right: 0, top: 0, bottom: 0, child: Center(child: IndexGem())),
      ],
    );
  }
}

// ============================================================
// فهرس السور
// ============================================================
class SurahIndexRow extends StatelessWidget {
  final Surah surah;
  final VoidCallback onTap;
  const SurahIndexRow({super.key, required this.surah, required this.onTap});

  static const TextStyle _style = TextStyle(
    fontFamily: QuranUiText.fontUi,
    fontSize: 22,
    fontWeight: FontWeight.bold,
    color: QuranUiColors.ink,
    height: 1.3,
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'سورة ${surah.name}، ${surah.ayahCount} آية، ${surah.revelationLabel}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: IndexCapsule(
            child: Row(
              textDirection: TextDirection.rtl,
              children: [
                Text(formatIndexNumber(surah.number), style: _style),
                const SizedBox(width: 8),
                Expanded(child: Text(surah.name, style: _style, overflow: TextOverflow.ellipsis)),
                Text(formatIndexNumber(surah.ayahCount), style: _style),
                const SizedBox(width: 10),
                RevelationBadge(isMeccan: surah.isMeccan, size: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// فهرس الأجزاء والأحزاب
// ============================================================
class JuzHeading extends StatelessWidget {
  final int juz;
  const JuzHeading({super.key, required this.juz});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
      child: Semantics(
        header: true,
        child: IndexCapsule(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Center(child: Text(juzTitle(juz), style: QuranUiText.title.copyWith(fontSize: 24))),
        ),
      ),
    );
  }
}

class HizbBanner extends StatelessWidget {
  final int hizb;
  const HizbBanner({super.key, required this.hizb});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Semantics(
        header: true,
        child: IndexCapsule(
          fill: const LinearGradient(
            colors: [QuranUiColors.purple, QuranUiColors.purpleDeep],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: Text(
              hizbTitle(hizb),
              style: QuranUiText.title.copyWith(fontSize: 24, color: QuranUiColors.ivory),
            ),
          ),
        ),
      ),
    );
  }
}

/// بطاقة موضع داخل حزب (بداية ربع حزب): مطلع الآية بخط المصحف، ثم السورة
/// والآية والصفحات. [quarterInHizb] و[endPage] اختياريان: يغيبان فقط في العرض
/// الاحتياطي حين لا تتوفر بيانات الأرباع، فلا تُرسم شارة ولا يُخترع نطاق.
class HizbEntryCard extends ConsumerWidget {
  final AyahRef start;
  final int startPage;
  final int? endPage;
  final int? quarterInHizb;
  final VoidCallback onTap;

  const HizbEntryCard({
    super.key,
    required this.start,
    required this.startPage,
    required this.onTap,
    this.endPage,
    this.quarterInHizb,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showMark = ref.watch(quranSettingsProvider.select((s) => s.showSilentMark));
    final ayah = ref.watch(quranAyahProvider(start)).value;
    final surahName = ref.watch(surahByNumberProvider(start.surah)).value?.name ?? '';

    var verse = ayah?.text ?? '';
    if (!showMark && verse.isNotEmpty) verse = stripSilentMark(verse, const []).text;

    final pages = endPage == null
        ? 'صفحة ${formatIndexNumber(startPage)}'
        : 'الصفحات : من ${formatIndexNumber(startPage)} إلى ${formatIndexNumber(endPage!)}';
    final info = '$surahName : ${formatIndexNumber(start.ayah)}   $pages';

    return Semantics(
      button: true,
      label: 'سورة $surahName، الآية ${start.ayah}، $pages',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: IndexCapsule(
            radius: 22,
            bothGems: false,
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
            child: Row(
              textDirection: TextDirection.rtl,
              children: [
                if (quarterInHizb != null) ...[
                  RubHizbMarker(filledQuarters: quarterInHizb!, size: 44),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        verse,
                        textDirection: TextDirection.rtl,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: QuranUiText.fontQuran,
                          fontSize: 21,
                          height: 1.7,
                          color: QuranUiColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        info,
                        textDirection: TextDirection.rtl,
                        style: QuranUiText.label.copyWith(fontSize: 14, color: QuranUiColors.mutedInk),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// شارة ربع الحزب: دائرة مقسومة أربعة أرباع تمتلئ بالفيروزي بعدد
/// [filledQuarters] (1..4) باتجاه عقارب الساعة من أعلى اليمين. المعنى مشتق من
/// ترتيب الربع داخل حزبه في بيانات الأرباع، وهو نمط الصورة المرجعية نفسه
/// (ربع، نصف، ثلاثة أرباع، كامل). مرسومة بالكود لتتغير مع البيانات.
class RubHizbMarker extends StatelessWidget {
  final int filledQuarters;
  final double size;
  const RubHizbMarker({super.key, required this.filledQuarters, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'ربع ${formatIndexNumber(filledQuarters)} من الحزب',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _RubHizbPainter(filledQuarters.clamp(1, 4))),
      ),
    );
  }
}

class _RubHizbPainter extends CustomPainter {
  final int filled;
  const _RubHizbPainter(this.filled);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final discR = r * 0.74;
    final disc = Rect.fromCircle(center: c, radius: discR);

    canvas.drawCircle(c, discR, Paint()..color = const Color(0xFFEFE4CC));
    final fillPaint = Paint()..color = QuranUiColors.turquoise;
    for (var i = 0; i < filled; i++) {
      canvas.drawArc(disc, -math.pi / 2 + i * math.pi / 2, math.pi / 2, true, fillPaint);
    }

    final cross = Paint()
      ..color = QuranUiColors.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.06;
    canvas.drawLine(Offset(c.dx, c.dy - discR), Offset(c.dx, c.dy + discR), cross);
    canvas.drawLine(Offset(c.dx - discR, c.dy), Offset(c.dx + discR, c.dy), cross);

    canvas.drawCircle(
      c,
      r * 0.8,
      Paint()
        ..color = QuranUiColors.gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.13,
    );
    canvas.drawCircle(
      c,
      r * 0.87,
      Paint()
        ..color = QuranUiColors.frameGoldDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.04,
    );

    final gem = Paint()..color = QuranUiColors.purple;
    final gemRing = Paint()
      ..color = QuranUiColors.goldLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.04;
    for (var i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      final p = Offset(c.dx + math.cos(a) * r * 0.86, c.dy + math.sin(a) * r * 0.86);
      canvas.drawCircle(p, r * 0.12, gem);
      canvas.drawCircle(p, r * 0.12, gemRing);
    }
  }

  @override
  bool shouldRepaint(covariant _RubHizbPainter oldDelegate) => oldDelegate.filled != filled;
}

// ============================================================
// زر الإعدادات الدائري المستقل
// ============================================================
class IndexSettingsButton extends StatelessWidget {
  final VoidCallback onTap;
  const IndexSettingsButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'الإعدادات',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [QuranUiColors.paperTop, QuranUiColors.paperBottom],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            border: Border.all(color: QuranUiColors.gold, width: 2),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3, offset: Offset(0, 1))],
          ),
          child: const Icon(Icons.settings_rounded, color: QuranUiColors.purple, size: 26),
        ),
      ),
    );
  }
}
