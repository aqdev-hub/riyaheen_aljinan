import 'package:flutter_test/flutter_test.dart';
import 'package:riyaheen_aljinan/features/tasmee3/data/recitation_word_timings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('توقيتات الحصري المعلّم تقصّ كلمة أو كلمتين فقط', () async {
    final timings = RecitationWordTimings.instance;
    final twoWords =
        await timings.clipRange(surah: 1, ayah: 1, firstWord: 0, maxWords: 2);
    expect(twoWords?.wordCount, 2);
    expect(twoWords?.startMs, 0);
    expect(twoWords?.endMs, 1520);

    final lastWord =
        await timings.clipRange(surah: 1, ayah: 1, firstWord: 3, maxWords: 2);
    expect(lastWord?.wordCount, 1);
    expect(lastWord?.startMs, 2800);
    expect(lastWord?.endMs, 4240);
  });

  test('لا تعيد التوقيتات مقطعًا أوسع من الحد أو خارج الآية', () async {
    final timings = RecitationWordTimings.instance;
    final oneWord =
        await timings.clipRange(surah: 1, ayah: 1, firstWord: 0, maxWords: 1);
    expect(oneWord?.wordCount, 1);
    expect(oneWord?.endMs, 820);
    expect(
        await timings.clipRange(surah: 1, ayah: 1, firstWord: 99, maxWords: 2),
        isNull);
  });

  test('لا يشمل التصحيح توقف الشيخ الطويل بين كلمتين', () async {
    final clip = await RecitationWordTimings.instance
        .clipRange(surah: 98, ayah: 6, firstWord: 6, maxWords: 2);
    expect(clip?.wordCount, 1);
    expect(clip?.startMs, 7360);
    expect(clip?.endMs, 13200);
  });
}
