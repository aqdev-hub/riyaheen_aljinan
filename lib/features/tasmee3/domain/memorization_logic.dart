import '../../quran/domain/entities/tafsir.dart' show AyahRef;

/// مستوى ثبات حفظ آية (0 غير محفوظة .. 5 راسخة) وجدولة المراجعة بالتباعد.
class AyahMemory {
  final int level;
  final double lastPercent;
  final DateTime lastReviewed;
  final int attempts;

  const AyahMemory({
    required this.level,
    required this.lastPercent,
    required this.lastReviewed,
    required this.attempts,
  });

  Map<String, Object> toJson() => {
        'l': level,
        'p': lastPercent,
        't': lastReviewed.toIso8601String(),
        'a': attempts,
      };

  static AyahMemory? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final l = raw['l'];
    final p = raw['p'];
    final t = raw['t'];
    final a = raw['a'];
    if (l is! int || p is! num || t is! String || a is! int) return null;
    final when = DateTime.tryParse(t);
    if (when == null) return null;
    return AyahMemory(level: l.clamp(0, 5), lastPercent: p.toDouble(), lastReviewed: when, attempts: a);
  }
}

/// أيام الانتظار قبل استحقاق المراجعة لكل مستوى
const List<int> kReviewIntervalDays = [0, 1, 3, 7, 14, 30];

/// المستوى بعد جلسة: ≥90 يرتفع، 75–90 يثبت، دون ذلك ينزل (لا ينزل عن 1 لآية سبق حفظها)
int nextLevel(int level, double percent) {
  if (percent >= 90) return level >= 5 ? 5 : level + 1;
  if (percent >= 75) return level < 1 ? 1 : level;
  if (level <= 1) return 1;
  return level - 1;
}

/// المستوى بعد تلقين ناجح لآية جديدة
const int kLevelAfterTalqeen = 1;

bool isDue(AyahMemory m, DateTime now) {
  final days = now.difference(m.lastReviewed).inDays;
  return days >= kReviewIntervalDays[m.level.clamp(0, 5)];
}

String memoryKey(int surah, int ayah) => '$surah:$ayah';

/// أول نطاق مستحق للمراجعة: أول آية مستحقة ثم ما يليها متصلًا من السورة نفسها
/// (حتى [maxLength]). null إن لم يكن هناك مستحق.
({AyahRef from, AyahRef to})? suggestReviewRange(
  Map<String, AyahMemory> memories,
  DateTime now, {
  int maxLength = 10,
}) {
  final due = <AyahRef>[];
  memories.forEach((key, m) {
    if (m.level >= 1 && isDue(m, now)) due.add(AyahRef.parse(key));
  });
  if (due.isEmpty) return null;
  due.sort();
  final first = due.first;
  var last = first;
  var length = 1;
  for (var i = 1; i < due.length && length < maxLength; i++) {
    final cur = due[i];
    if (cur.surah == last.surah && cur.ayah == last.ayah + 1) {
      last = cur;
      length++;
    } else {
      break;
    }
  }
  return (from: first, to: last);
}
