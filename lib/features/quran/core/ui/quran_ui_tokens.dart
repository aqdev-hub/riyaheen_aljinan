import 'package:flutter/material.dart';

/// ألوان وأنماط الهوية البصرية الموحدة (بنفسجي ملكي + ذهبي + ورق عاجي).
class QuranUiColors {
  QuranUiColors._();

  static const Color purpleDeep = Color(0xFF2A1040);
  static const Color purple = Color(0xFF4A1F6B);
  static const Color gold = Color(0xFFD4A843);
  static const Color goldLight = Color(0xFFF0D98A);
  static const Color goldDark = Color(0xFF8A6508);
  static const Color ivory = Color(0xFFFBF3E0);
  static const Color parchment = Color(0xFFF3E6C8);
  static const Color ink = Color(0xFF2B1B3D);
  static const Color inkBlue = Color(0xFF1F2A44);
  static const Color cardFill = Color(0xFFFBF1DC);
  static const Color cardBorder = Color(0xFFC9A04A);

  // ===== إضافات نظام التصميم v5 (الإطار الموحّد والفهارس) =====

  /// تدرج الذهب المعتّق لحدود الإطارات (فاتح ← أساسي ← داكن)
  static const Color frameGoldLight = Color(0xFFF3DC9C);
  static const Color frameGoldDark = Color(0xFF9A6F1B);

  /// تدرج الورق العاجي داخل الإطار (أعلى ← أسفل)
  static const Color paperTop = Color(0xFFFFF8E7);
  static const Color paperBottom = Color(0xFFF1E2C0);

  /// الفيروزي: يُستخدم لتعبئة شارة ربع الحزب فقط
  static const Color turquoise = Color(0xFF187C91);

  /// رمادي دافئ للسطور الثانوية (مرجع السورة والصفحات)
  static const Color mutedInk = Color(0xFF7A7280);

  /// تظليل الآية المحددة: أزرق فاتح شبه شفاف (يعطي ~#CCE8E4 فوق الأخضر الفاتح كالمرجع)
  /// تمييز كلمة البحث داخل نتيجة الآية (خلفية ذهبية شفافة لا تغيّر النص)
  static const Color searchHighlight = Color(0x66D4A843);

  static const Color selectionBlue = Color(0x8CB8DDF0);
}

class PageBackgroundOption {
  final String name;
  final Color color;
  const PageBackgroundOption(this.name, this.color);
}

class QuranPageBackgrounds {
  QuranPageBackgrounds._();

  /// قيم الألوان مقيسة من لقطة نافذة «لون الخلفية» المرجعية نفسها
  static const List<PageBackgroundOption> options = [
    PageBackgroundOption('أبيض', Color(0xFFFFFFFF)),
    PageBackgroundOption('عاجي', Color(0xFFFBF6EC)),
    PageBackgroundOption('بيج', Color(0xFFF5ECD6)),
    PageBackgroundOption('رملي', Color(0xFFEEDDBF)),
    PageBackgroundOption('كهرماني', Color(0xFFF8E3B8)),
    PageBackgroundOption('وردي', Color(0xFFF8E1E1)),
    PageBackgroundOption('لافندر', Color(0xFFE8E0F6)),
    PageBackgroundOption('سماوي', Color(0xFFDCEDF7)),
    PageBackgroundOption('أخضر', Color(0xFFE3F0E1)),
    PageBackgroundOption('نعناعي', Color(0xFFDBF0E6)),
    PageBackgroundOption('رمادي', Color(0xFFE8E8E8)),
  ];

  static const int defaultColorValue = 0xFFF5ECD6; // بيج
}

class QuranUiText {
  QuranUiText._();

  static const String fontUi = 'Scheherazade';
  static const String fontQuran = 'Uthmanic';

  static const TextStyle title = TextStyle(
    fontFamily: fontUi, fontSize: 22, fontWeight: FontWeight.bold, color: QuranUiColors.ink, height: 1.4);
  static const TextStyle body = TextStyle(
    fontFamily: fontUi, fontSize: 16, height: 1.9, color: QuranUiColors.ink);
  static const TextStyle label = TextStyle(
    fontFamily: fontUi, fontSize: 13, fontWeight: FontWeight.bold, color: QuranUiColors.ink, height: 1.2);
}
