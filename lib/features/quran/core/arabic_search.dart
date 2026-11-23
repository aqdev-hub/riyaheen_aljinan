/// تطبيع النص العربي للبحث وإيجاد مواضع التطابق داخل النص الأصلي.
///
/// المحرك الوحيد المستخدم في «البحث» وفي «تمييز كلمة البحث»، فلا يختلفان أبدًا:
/// ما يعدّه البحث نتيجة هو بالضبط ما يُظلَّل. التمييز لا يغيّر النص القرآني
/// ولا تشكيله؛ يُحسب فقط مدى الأحرف المطابِقة (مع حركاتها) داخل النص الأصلي.
library;

/// هل الرمز مما يُهمَل عند المقارنة: التشكيل، الألف الخنجرية، التطويل، وعلامات
/// الوقف والضبط القرآنية الصغيرة (۟ ۡ ۖ ۥ ...) و علامات الحزب والسجدة.
bool isArabicIgnorable(int c) =>
    (c >= 0x064B && c <= 0x065F) ||
    c == 0x0670 ||
    c == 0x0640 ||
    (c >= 0x06D6 && c <= 0x06ED) ||
    (c >= 0x0610 && c <= 0x061A);

int _fold(int c) {
  switch (c) {
    case 0x0625: // إ
    case 0x0623: // أ
    case 0x0622: // آ
    case 0x0671: // ٱ
      return 0x0627; // ا
    case 0x0629: // ة
      return 0x0647; // ه
    case 0x0649: // ى
      return 0x064A; // ي
    default:
      return c;
  }
}

/// نص مطبَّع مع خريطة من موضع كل حرف فيه إلى موضعه في النص الأصلي
class _Normalized {
  final String text;
  final List<int> map;
  const _Normalized(this.text, this.map);
}

_Normalized _normalizeWithMap(String input) {
  final buf = StringBuffer();
  final map = <int>[];
  for (var i = 0; i < input.length; i++) {
    final c = input.codeUnitAt(i);
    if (isArabicIgnorable(c)) continue;
    buf.writeCharCode(_fold(c));
    map.add(i);
  }
  return _Normalized(buf.toString(), map);
}

/// تطبيع للمقارنة: بلا تشكيل ولا علامات، وتوحيد الألف والتاء المربوطة والألف المقصورة
String normalizeArabicForSearch(String input) {
  final buf = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    final c = input.codeUnitAt(i);
    if (isArabicIgnorable(c)) continue;
    buf.writeCharCode(_fold(c));
  }
  return buf.toString().trim();
}

/// مواضع [query] داخل [text] الأصلي كأزواج (بداية، نهاية) غير متداخلة.
/// النهاية تشمل حركات آخر حرف مطابِق كي لا يُفصل الحرف عن تشكيله.
List<(int, int)> findArabicMatches(String text, String query) {
  final q = normalizeArabicForSearch(query);
  if (q.isEmpty) return const [];
  final n = _normalizeWithMap(text);
  final out = <(int, int)>[];
  var from = 0;
  while (from <= n.text.length - q.length) {
    final idx = n.text.indexOf(q, from);
    if (idx < 0) break;
    final start = n.map[idx];
    var end = n.map[idx + q.length - 1] + 1;
    while (end < text.length && isArabicIgnorable(text.codeUnitAt(end))) {
      end++;
    }
    out.add((start, end));
    from = idx + q.length;
  }
  return out;
}
