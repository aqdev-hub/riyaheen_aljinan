import 'package:share_plus/share_plus.dart';

import '../../core/quran_design/quran_design.dart' show toEasternArabicDigits;

/// صيغة اقتباس الآية للمشاركة: قال تعالى: ﴿ الآية ﴾ [سورة س - الآية ن]
String formatAyahQuote(String ayahText, String surahName, int ayah) =>
    'قال تعالى: ﴿ $ayahText ﴾\n\n[سورة $surahName - الآية ${toEasternArabicDigits(ayah)}]';

Future<void> shareRawText(String text, {String? subject}) async {
  await SharePlus.instance.share(ShareParams(text: text, subject: subject));
}
