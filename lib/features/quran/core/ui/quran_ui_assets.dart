/// مسارات الأصول الرسومية لقسم القرآن (مركزية: غيّر الملفات أو المسارات هنا
/// فقط دون المساس بمنطق الشاشات). المقاسات بالبكسل كما في الحزمة الأصلية.
class QuranUiAssets {
  QuranUiAssets._();

  static const String _root = 'assets/ui';

  // ===== أصول الحزمة الأصلية التي ما زالت مستخدمة =====
  static const String purpleBackground = '$_root/backgrounds/purple_ornate_background.png'; // 720×1600
  static const String colorPalettePanel = '$_root/components/color_palette_panel.png'; // 720×820

  static const String surahBanner = '$_root/decorations/surah_title_banner.png'; // 900×120
  static const String roundButton = '$_root/buttons/ornate_round_button.png'; // 270×270
  static const String closeButton = '$_root/components/icon_close_ornate.png'; // 300×300
  static const String searchField = '$_root/components/search_field.png'; // 720×140
  static const String tabSelected = '$_root/components/tab_selected.png'; // 690×180
  static const String tabNormal = '$_root/components/tab_normal.png'; // 690×180

  static const double surahBannerRatio = 900 / 120;
  static const double searchFieldRatio = 720 / 140;
  static const double tabRatio = 690 / 180;

  /// صفيحة اسم السورة داخل الشريط (نسبة من العرض): قيست من الصورة نفسها
  static const double bannerPlateStart = 316 / 900;
  static const double bannerPlateWidth = (583 - 316) / 900;

  // ===== أصول نظام التصميم v5 (assets/ui/ornaments و assets/ui/icons) =====
  static const String _ornaments = '$_root/ornaments';
  static const String _icons = '$_root/icons';

  static const String floralTopLeft = '$_ornaments/floral_top_left.png'; // 266×326
  static const String floralTopRight = '$_ornaments/floral_top_right.png'; // 285×325
  static const String floralBottomLeft = '$_ornaments/floral_bottom_left.png'; // 339×374
  static const String floralBottomRight = '$_ornaments/floral_bottom_right.png'; // 314×374
  static const String lanternHanging = '$_ornaments/lantern_hanging.png'; // 132×367
  static const String mosqueSilhouette = '$_ornaments/mosque_silhouette.png'; // 431×215
  static const String goldPurpleMedallion = '$_ornaments/gold_purple_medallion.png'; // 217×178
  static const String ayahMedallion = '$_ornaments/ayah_medallion_ornate.png'; // 273×299
  static const String roundPurpleBadge = '$_ornaments/round_purple_gold_badge.png'; // 237×245
  static const String surahHeaderTurquoise = '$_ornaments/surah_header_turquoise.png'; // 687×210
  static const String dividerSlim = '$_ornaments/divider_slim_jeweled.png'; // 363×120
  static const String dividerSimple = '$_ornaments/divider_simple_jeweled.png'; // 410×81
  static const String dividerCenter = '$_ornaments/divider_center_jeweled.png'; // 427×177

  static const String kaabaBadge = '$_icons/kaaba_ornate.png'; // 298×298 — الكعبة وحدها
  static const String greenDomeBadge = '$_icons/green_dome_ornate.png'; // 297×297 — القبة الخضراء والمئذنة
  static const String quranSectionIcon = '$_icons/quran_section_icon.png'; // 192×192 — أيقونة قسم القرآن
}
