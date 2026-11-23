import '../../domain/entities/tajweed_annotation.dart';

/// علامة الدائرة الصغيرة فوق الحرف الساكت (۟)
const int silentMarkCodeUnit = 0x06DF;

/// نص + أحكامه بعد حذف علامة الحرف الساكت (إن طُلب إخفاؤها)، مع إعادة
/// مواءمة فهارس أحكام التجويد لتبقى مطابقة للنص الجديد.
class StrippedText {
  final String text;
  final List<TajweedAnnotation> annotations;
  const StrippedText(this.text, this.annotations);
}

StrippedText stripSilentMark(String text, List<TajweedAnnotation> annotations) {
  if (!text.runes.contains(silentMarkCodeUnit)) return StrippedText(text, annotations);

  final sb = StringBuffer();
  final map = List<int>.filled(text.length + 1, 0); // الفهرس القديم → الجديد
  var newIdx = 0;
  for (var i = 0; i < text.length; i++) {
    map[i] = newIdx;
    final cu = text.codeUnitAt(i);
    if (cu == silentMarkCodeUnit) continue;
    sb.writeCharCode(cu);
    newIdx++;
  }
  map[text.length] = newIdx;

  final result = <TajweedAnnotation>[];
  for (final a in annotations) {
    final st = map[a.start.clamp(0, text.length)];
    final en = map[a.end.clamp(0, text.length)];
    if (en > st) result.add(TajweedAnnotation(start: st, end: en, rule: a.rule));
  }
  return StrippedText(sb.toString(), result);
}
