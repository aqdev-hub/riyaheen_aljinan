import 'package:flutter_test/flutter_test.dart';
import 'package:riyaheen_aljinan/features/quran/domain/audio/audio_logic.dart';
import 'package:riyaheen_aljinan/features/quran/domain/entities/reciter.dart';
import 'package:riyaheen_aljinan/features/quran/domain/entities/tafsir.dart';

void main() {
  const counts = {1: 7, 2: 286, 113: 5, 114: 6};

  test('اسم الملف والرابط', () {
    expect(audioFileName(2, 255), '002255.mp3');
    expect(audioFileName(114, 6), '114006.mp3');
    expect(ayahAudioUrl('Alafasy_128kbps', 1, 1), 'https://everyayah.com/data/Alafasy_128kbps/001001.mp3');
  });

  test('الآية التالية عبر حدود السور', () {
    expect(nextAyahRef(const AyahRef(1, 6), counts), const AyahRef(1, 7));
    expect(nextAyahRef(const AyahRef(1, 7), counts), const AyahRef(2, 1));
    expect(nextAyahRef(const AyahRef(114, 6), counts), isNull);
  });

  test('الآية السابقة عبر حدود السور', () {
    expect(previousAyahRef(const AyahRef(2, 1), counts), const AyahRef(1, 7));
    expect(previousAyahRef(const AyahRef(1, 1), counts), isNull);
    expect(previousAyahRef(const AyahRef(2, 5), counts), const AyahRef(2, 4));
  });

  test('نطاق الآيات', () {
    expect(ayahRange(const AyahRef(1, 6), const AyahRef(2, 2), counts), const [AyahRef(1, 6), AyahRef(1, 7), AyahRef(2, 1), AyahRef(2, 2)]);
    expect(ayahRange(const AyahRef(1, 3), const AyahRef(1, 3), counts), const [AyahRef(1, 3)]);
    expect(ayahRange(const AyahRef(2, 1), const AyahRef(1, 7), counts), isEmpty);
  });

  test('clampInt', () {
    expect(clampInt(-3, 0, 60), 0);
    expect(clampInt(99, 0, 60), 60);
    expect(clampInt(7, 0, 60), 7);
  });

  test('قائمة القراء: معرّفات فريدة ومجلدات غير فارغة وافتراضي موجود', () {
    final ids = kReciters.map((r) => r.id).toSet();
    expect(ids.length, kReciters.length);
    expect(kReciters.every((r) => r.folder.isNotEmpty && r.name.isNotEmpty), isTrue);
    expect(reciterById(kDefaultReciterId).id, kDefaultReciterId);
    expect(reciterById('غير موجود').id, kDefaultReciterId);
    expect(reciterNameForFolder('Alafasy_128kbps'), 'مشاري العفاسي');
    expect(reciterNameForFolder('x'), 'x');
  });
}
