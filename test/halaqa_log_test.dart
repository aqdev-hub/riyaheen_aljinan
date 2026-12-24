import 'package:flutter_test/flutter_test.dart';
import 'package:riyaheen_aljinan/features/tasmee3/data/halaqa_log.dart';

void main() {
  test('السجل: تسجيل وسم ووقت ونسخ مع الترويسة', () {
    final log = HalaqaLog.instance..clear();
    hlog('SPEECH', 'initialize() -> true');
    hlog('RESULT', 'سطر\nمتعدد');
    expect(log.length, 2);
    final dump = log.dump(header: 'رأس');
    expect(dump, contains('رأس'));
    expect(dump, contains('SPEECH: initialize() -> true'));
    expect(dump.contains('سطر ⏎ متعدد'), isTrue);
  });

  test('السجل: حدّ الأسطر وطول السطر', () {
    final log = HalaqaLog.instance..clear();
    for (var i = 0; i < HalaqaLog.maxLines + 50; i++) {
      hlog('T', 'رقم $i');
    }
    expect(log.length, HalaqaLog.maxLines);
    expect(log.dump().contains('رقم 0 '), isFalse);
    log.clear();
    hlog('T', 'ا' * 1000);
    expect(log.dump().length < 600, isTrue);
  });
}
