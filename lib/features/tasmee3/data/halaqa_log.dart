/// سجل تشخيصي في الذاكرة لحلقة التسميع: كل خطوة (حالات الشاشة، الميكروفون،
/// نتائج التعرف، المؤقتات، تشغيل صوت الشيخ، الأخطاء) بالتوقيت. يُنسخ كله إلى
/// الحافظة بالضغط المطوّل على عنوان أي شاشة من شاشات التسميع، لتحليل ما يحدث.
///
/// الذاكرة فقط (يزول بإغلاق التطبيق)، ومقيَّد الحجم كي لا يتجاوز حدّ الحافظة.
class HalaqaLog {
  HalaqaLog._();
  static final HalaqaLog instance = HalaqaLog._();

  static const int maxLines = 2500;
  static const int maxLineLength = 400;

  final List<String> _lines = [];
  final Stopwatch _clock = Stopwatch()..start();

  int get length => _lines.length;

  void add(String tag, String message) {
    final t = DateTime.now();
    var text = message.replaceAll('\n', ' ⏎ ');
    if (text.length > maxLineLength) text = '${text.substring(0, maxLineLength)}…';
    _lines.add('${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}.${t.millisecond.toString().padLeft(3, '0')} '
        '[+${_clock.elapsedMilliseconds}ms] $tag: $text');
    if (_lines.length > maxLines) _lines.removeRange(0, _lines.length - maxLines);
  }

  void clear() => _lines.clear();

  String dump({String header = ''}) {
    final b = StringBuffer();
    if (header.isNotEmpty) {
      b
        ..writeln(header)
        ..writeln('----------------------------------------');
    }
    b.writeAll(_lines, '\n');
    return b.toString();
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}

/// اختصار للتسجيل
void hlog(String tag, String message) => HalaqaLog.instance.add(tag, message);
