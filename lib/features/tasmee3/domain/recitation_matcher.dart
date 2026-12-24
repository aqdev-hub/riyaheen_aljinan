/// مطابقة ما يسمعه المتعرّف على الكلام بنص الآيات المتوقَّع، كلمةً كلمة.
///
/// خوارزمية محاذاة (برمجة ديناميكية) تسمح بـ: مطابقة، إبدال (كلمة خاطئة)،
/// إسقاط (كلمة ناقصة)، إدراج (كلمة زائدة)، ودمج/تقسيم كلمتين (المتعرّف قد
/// يلصق «ولا» أو يفصل «ما لك»). التشابه بين كلمتين يُقاس على «هيكلهما»
/// بلا الألف (فالرسم العثماني «ٱلْعَٰلَمِينَ» والإملائي «العالمين» يتطابقان).
///
/// حدود صريحة: المتعرّف يعيد كلمات بلا تشكيل، فلا يمكن كشف خطأ في الحركات
/// أو التجويد من الصوت؛ هنا تُكشف الكلمات الخاطئة والناقصة والزائدة فقط.
library;

enum WordStatus { pending, correct, wrong, missing }

/// درجات الصرامة. القيم المحفوظة بالفهرس: أضِف الجديد في النهاية دائمًا.
/// - lenient 0.60 · normal 0.80 · strict 0.90 · literal = تطابق حرفي للهيكل (بلا الألف)
enum Strictness { lenient, normal, strict, literal }

double similarityThreshold(Strictness s) {
  switch (s) {
    case Strictness.lenient:
      return 0.60;
    case Strictness.normal:
      return 0.80;
    case Strictness.strict:
      return 0.90;
    case Strictness.literal:
      return 1.0;
  }
}

class WordResult {
  final WordStatus status;
  final String? heard;
  const WordResult(this.status, [this.heard]);
}

/// كلمة زائدة سُمعت بعد الكلمة المتوقعة ذات الفهرس [afterIndex] (-1 = قبل الأولى)
class ExtraWord {
  final int afterIndex;
  final String heard;
  const ExtraWord(this.afterIndex, this.heard);
}

class MatchResult {
  final List<WordResult> words;
  final List<ExtraWord> extras;

  /// عدد الكلمات المتوقعة التي استهلكتها المحاذاة (ما بعدها «لم يُقرأ بعد»)
  final int cursor;
  const MatchResult(this.words, this.extras, this.cursor);

  int count(WordStatus s) => words.where((w) => w.status == s).length;
  int get correct => count(WordStatus.correct);
  int get wrong => count(WordStatus.wrong);
  int get missing => count(WordStatus.missing);
  int get total => words.length;
  bool get complete => cursor >= words.length;
}

String _skeleton(String norm) => norm.replaceAll('ا', '');

int levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0);
    cur[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      var v = prev[j - 1] + cost;
      if (prev[j] + 1 < v) v = prev[j] + 1;
      if (cur[j - 1] + 1 < v) v = cur[j - 1] + 1;
      cur[j] = v;
    }
    prev = cur;
  }
  return prev[b.length];
}

/// تشابه بين 0 و1 على الهيكل بلا ألف؛ الكلمات القصيرة جدًا تُطابَق حرفيًا فقط
double wordSimilarity(String aNorm, String bNorm) {
  final a = _skeleton(aNorm);
  final b = _skeleton(bNorm);
  if (a.isEmpty && b.isEmpty) return 1;
  if (a.isEmpty || b.isEmpty) return 0;
  if (a == b) return 1;
  if (a.length <= 2 || b.length <= 2) return 0;
  final longest = a.length > b.length ? a.length : b.length;
  return 1 - levenshtein(a, b) / longest;
}

// أكواد خطوات المحاذاة
const int _none = 0, _diag = 1, _extra = 2, _missing = 3, _mergeHeard = 4, _splitHeard = 5;

/// يحاذي [heardNorm] مع [expectedNorm].
/// - [finalize] = false (تسميع جارٍ): ما بعد آخر كلمة مقروءة «pending» لا «missing».
/// - [finalize] = true: كل المتوقَّع مستهلَك؛ الباقي ناقص.
MatchResult matchRecitation({
  required List<String> expectedNorm,
  required List<String> heardNorm,
  Strictness strictness = Strictness.normal,
  bool finalize = false,
}) {
  final m = expectedNorm.length;
  final n = heardNorm.length;
  final th = similarityThreshold(strictness);

  double pairCost(String h, String e) {
    final s = wordSimilarity(h, e);
    return s >= th ? (1 - s) * 0.3 : 1.0;
  }

  bool similar(String h, String e) => wordSimilarity(h, e) >= th;

  final dp = List.generate(n + 1, (_) => List<double>.filled(m + 1, double.infinity));
  final how = List.generate(n + 1, (_) => List<int>.filled(m + 1, _none));
  dp[0][0] = 0;
  for (var i = 0; i <= n; i++) {
    for (var j = 0; j <= m; j++) {
      if (i == 0 && j == 0) continue;
      var best = double.infinity;
      var move = _none;
      void consider(double cost, int code) {
        if (cost < best - 1e-9) {
          best = cost;
          move = code;
        }
      }

      // الأفضلية عند التعادل: قطري ثم دمج/تقسيم ثم ناقص ثم زائد
      if (i > 0 && j > 0) consider(dp[i - 1][j - 1] + pairCost(heardNorm[i - 1], expectedNorm[j - 1]), _diag);
      if (i > 0 && j > 1 && similar(heardNorm[i - 1], expectedNorm[j - 2] + expectedNorm[j - 1])) {
        consider(dp[i - 1][j - 2] + 0.15, _mergeHeard);
      }
      if (i > 1 && j > 0 && similar(heardNorm[i - 2] + heardNorm[i - 1], expectedNorm[j - 1])) {
        consider(dp[i - 2][j - 1] + 0.15, _splitHeard);
      }
      if (j > 0) consider(dp[i][j - 1] + 1, _missing);
      if (i > 0) consider(dp[i - 1][j] + 1, _extra);
      dp[i][j] = best;
      how[i][j] = move;
    }
  }

  // عمود النهاية: الكل (finalize) أو أفضل بادئة (الأكبر عند التعادل)
  var endJ = m;
  if (!finalize) {
    var bestCost = double.infinity;
    for (var j = 0; j <= m; j++) {
      if (dp[n][j] <= bestCost + 1e-9) {
        bestCost = dp[n][j];
        endJ = j;
      }
    }
  }

  final words = List<WordResult>.filled(m, const WordResult(WordStatus.pending));
  final extras = <ExtraWord>[];
  var i = n;
  var j = endJ;
  while (i > 0 || j > 0) {
    final move = how[i][j];
    switch (move) {
      case _diag:
        final s = wordSimilarity(heardNorm[i - 1], expectedNorm[j - 1]);
        words[j - 1] = s >= th
            ? WordResult(WordStatus.correct, heardNorm[i - 1])
            : WordResult(WordStatus.wrong, heardNorm[i - 1]);
        i--;
        j--;
      case _mergeHeard:
        words[j - 1] = WordResult(WordStatus.correct, heardNorm[i - 1]);
        words[j - 2] = WordResult(WordStatus.correct, heardNorm[i - 1]);
        i--;
        j -= 2;
      case _splitHeard:
        words[j - 1] = WordResult(WordStatus.correct, '${heardNorm[i - 2]} ${heardNorm[i - 1]}');
        i -= 2;
        j--;
      case _missing:
        words[j - 1] = const WordResult(WordStatus.missing);
        j--;
      case _extra:
        extras.add(ExtraWord(j - 1, heardNorm[i - 1]));
        i--;
      default:
        i = 0;
        j = 0;
    }
  }
  return MatchResult(words, extras.reversed.toList(), endJ);
}
