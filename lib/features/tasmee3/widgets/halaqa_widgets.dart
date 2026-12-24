import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../quran/core/ui/ornate_components.dart';
import '../../quran/core/ui/quran_ui_tokens.dart';
import '../domain/halaqa_models.dart';
import '../domain/recitation_matcher.dart';

/// ألوان التقييم. الأخضر والأحمر داكنان بما يكفي للقراءة على الورق العاجي.
class HalaqaColors {
  HalaqaColors._();

  static const Color correct = Color(0xFF2E7D32);
  static const Color wrong = Color(0xFFC62828);
  static const Color missing = Color(0xFFEF6C00);
  static const Color hesitation = Color(0xFFB8860B);
  static const Color pendingHidden = Color(0x55000000);
}

/// نص آية بألوان التقييم كلمةً كلمة.
/// - [hidden] = true (تسميع من الحفظ): الكلمات التي لم تُقرأ بعد تظهر نقاطًا؛
///   والخاطئة/الناقصة تُكشف بصحيحها بعد أن تُقيَّم.
/// - الصحيحة خضراء، الخاطئة حمراء بخط متعرج، الناقصة برتقالية.
class AyahWordsView extends StatelessWidget {
  final HalaqaAyah ayah;
  final List<WordResult>? results;
  final bool hidden;
  final List<ExtraWord> extras;
  final double fontSize;

  const AyahWordsView({
    super.key,
    required this.ayah,
    this.results,
    this.hidden = false,
    this.extras = const [],
    this.fontSize = 26,
  });

  TextStyle _base() => TextStyle(fontFamily: QuranUiText.fontQuran, fontSize: fontSize, height: 2.0, color: QuranUiColors.ink);

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    for (var k = 0; k < ayah.words.length; k++) {
      final word = ayah.words[k];
      final status = results != null && k < results!.length ? results![k].status : WordStatus.pending;
      TextStyle style = _base();
      var text = word.text;
      switch (status) {
        case WordStatus.correct:
          style = style.copyWith(color: HalaqaColors.correct);
        case WordStatus.wrong:
          style = style.copyWith(
            color: HalaqaColors.wrong,
            decoration: TextDecoration.underline,
            decorationStyle: TextDecorationStyle.wavy,
            decorationColor: HalaqaColors.wrong,
          );
        case WordStatus.missing:
          style = style.copyWith(
            color: HalaqaColors.missing,
            decoration: TextDecoration.underline,
            decorationStyle: TextDecorationStyle.dotted,
            decorationColor: HalaqaColors.missing,
          );
        case WordStatus.pending:
          if (hidden) {
            text = '•' * (word.norm.length.clamp(2, 6));
            style = style.copyWith(color: HalaqaColors.pendingHidden, fontFamily: QuranUiText.fontUi, fontSize: fontSize * 0.7);
          }
      }
      spans.add(TextSpan(text: text, style: style));
      if (k < ayah.words.length - 1) spans.add(TextSpan(text: ' ', style: _base()));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(children: spans),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
        ),
        if (extras.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              alignment: WrapAlignment.center,
              textDirection: TextDirection.rtl,
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final e in extras)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: HalaqaColors.wrong.withValues(alpha: 0.7)),
                    ),
                    child: Text('زيادة: ${e.heard}', style: QuranUiText.label.copyWith(fontSize: 12, color: HalaqaColors.wrong)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// بطاقة آية بإطار ذهبي مزدوج ورقمها؛ [highlight] يبرز الآية الجارية
class HalaqaAyahCard extends StatelessWidget {
  final HalaqaAyah ayah;
  final Widget child;
  final bool highlight;
  final Widget? footer;

  const HalaqaAyahCard({super.key, required this.ayah, required this.child, this.highlight = false, this.footer});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: highlight ? QuranUiColors.purple : QuranUiColors.cardBorder, width: highlight ? 2 : 1.2),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: highlight ? const Color(0xFFFFF7E0) : QuranUiColors.cardFill,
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
                AyahNumberDisc(number: ayah.ayah, size: 32),
                const SizedBox(width: 8),
                Expanded(child: child),
              ],
            ),
            if (footer != null) footer!,
          ],
        ),
      ),
    );
  }
}

/// فقاعة المعلّم: صورة رمزية + رسالة. الرسائل نصوص من التطبيق (لا اقتباسات
/// عن الشيخ)؛ الصوت الوحيد المنسوب إليه هو تلاوته المسجَّلة للآيات.
class SheikhBubble extends StatelessWidget {
  final String message;
  final bool speaking;
  const SheikhBubble({super.key, required this.message, this.speaking = false});

  @override
  Widget build(BuildContext context) {
    Widget avatar = Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(colors: [Color(0xFF5B2A80), Color(0xFF2A1040)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: QuranUiColors.gold, width: 2.4),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: Icon(speaking ? Icons.graphic_eq_rounded : Icons.record_voice_over_rounded, color: QuranUiColors.goldLight, size: 28),
    );
    if (speaking) {
      avatar = avatar.animate(onPlay: (c) => c.repeat(reverse: true)).scaleXY(begin: 1.0, end: 1.1, duration: 600.ms);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      textDirection: TextDirection.rtl,
      children: [
        avatar,
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: QuranUiColors.cardFill,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: QuranUiColors.gold, width: 1.4),
            ),
            child: Text(message, textDirection: TextDirection.rtl, style: QuranUiText.body.copyWith(fontSize: 16, height: 1.6)),
          ),
        ),
      ],
    );
  }
}

/// زر الميكروفون: ينبض أثناء الاستماع
class HalaqaMicButton extends StatelessWidget {
  final bool listening;
  final VoidCallback? onTap;
  const HalaqaMicButton({super.key, required this.listening, this.onTap});

  @override
  Widget build(BuildContext context) {
    Widget button = Container(
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: listening ? const [Color(0xFFC62828), Color(0xFF7F1010)] : const [QuranUiColors.purple, QuranUiColors.purpleDeep],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: Border.all(color: QuranUiColors.gold, width: 3),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Icon(listening ? Icons.mic_rounded : Icons.mic_none_rounded, color: QuranUiColors.ivory, size: 44),
    );
    if (listening) {
      button = button.animate(onPlay: (c) => c.repeat(reverse: true)).scaleXY(begin: 1.0, end: 1.1, duration: 700.ms);
    }
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: listening ? 'جارٍ الاستماع إليك' : 'ابدأ التسميع',
      child: GestureDetector(
        onTap: onTap,
        child: Opacity(opacity: onTap == null && !listening ? 0.4 : 1, child: button),
      ),
    );
  }
}
