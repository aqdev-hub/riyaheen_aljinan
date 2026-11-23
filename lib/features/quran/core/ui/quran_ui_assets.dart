/// مسارات الأصول الرسومية لقسم القرآن (مركزية: غيّر الملفات أو المسارات هنا
/// فقط دون المساس بمنطق الشاشات). المقاسات بالبكسل كما في الحزمة الأصلية.
class QuranUiAssets {
  QuranUiAssets._();

  static const String _root = 'assets/ui';

  static const String purpleBackground = '$_root/backgrounds/purple_ornate_background.png'; // 720×1600
  static const String parchmentFrame = '$_root/frames/parchment_frame.png'; // 720×1392
  static const String parchmentDialogFrame = '$_root/frames/parchment_dialog_frame.png'; // 720×1000
  static const String purpleDialogFrame = '$_root/frames/purple_dialog_frame.png'; // 720×820
  static const String colorPalettePanel = '$_root/components/color_palette_panel.png'; // 720×820
  static const String bottomInfoPanel = '$_root/components/bottom_info_panel.png'; // 720×190

  static const String surahBanner = '$_root/decorations/surah_title_banner.png'; // 900×120
  static const String goldDivider = '$_root/decorations/gold_divider.png'; // 900×100
  static const String ayahMarker = '$_root/markers/ayah_marker.png'; // 270×270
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
}
