import '../../quran/core/arabic_search.dart' show normalizeArabicForSearch;

/// كلمة من آية: [text] كما تُعرض (مع علامات الوقف الملحقة بها)، و[start]/[end]
/// موضعها في نص الآية الأصلي (لربطها بأحكام التجويد)، و[norm] صورتها المطبَّعة
/// للمقارنة مع ما يسمعه المتعرّف على الكلام.
class AyahWord {
  final String text;
  final int start;
  final int end;
  final String norm;
  const AyahWord(this.text, this.start, this.end, this.norm);
}

bool _isMarkOnly(String piece) {
  if (piece.isEmpty) return false;
  for (final r in piece.runes) {
    final ok = (r >= 0x06D6 && r <= 0x06ED) ||
        (r >= 0x0610 && r <= 0x061A) ||
        (r >= 0x064B && r <= 0x065F) ||
        r == 0x0670 ||
        r == 0x0640;
    if (!ok) return false;
  }
  return true;
}

/// تطبيع للمقارنة بالمسموع: التطبيع العام للبحث + توحيد الهمزات على الواو والياء
String normalizeForRecognition(String input) {
  var t = normalizeArabicForSearch(input);
  t = t.replaceAll('ؤ', 'و').replaceAll('ئ', 'ي').replaceAll('ء', '');
  return t;
}

/// يقسّم نص الآية إلى كلمات بالقاعدة نفسها لقارئ المصحف: علامات الوقف المنفردة
/// تُلحق بالكلمة السابقة (وعلامة الحزب بالتالية).
List<AyahWord> tokenizeAyah(String text) {
  final raw = <(int, int)>[];
  int? pendingStart;
  var i = 0;
  final n = text.length;
  while (i < n) {
    while (i < n && text[i] == ' ') {
      i++;
    }
    if (i >= n) break;
    var j = i;
    while (j < n && text[j] != ' ') {
      j++;
    }
    final piece = text.substring(i, j);
    if (_isMarkOnly(piece)) {
      if (raw.isNotEmpty) {
        raw[raw.length - 1] = (raw.last.$1, j);
      } else {
        pendingStart ??= i;
      }
    } else {
      raw.add((pendingStart ?? i, j));
      pendingStart = null;
    }
    i = j;
  }
  return [
    for (final (s, e) in raw) AyahWord(text.substring(s, e), s, e, normalizeForRecognition(text.substring(s, e))),
  ];
}

/// كلمات المسموع (من نص المتعرّف) مطبَّعة، بلا الفارغ
List<String> heardWords(String transcript) {
  return [
    for (final w in transcript.split(RegExp(r'\s+')))
      if (normalizeForRecognition(w).isNotEmpty) normalizeForRecognition(w),
  ];
}
