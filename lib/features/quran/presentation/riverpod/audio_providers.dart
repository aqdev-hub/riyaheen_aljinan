import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import 'quran_providers.dart';

/// حالة التلاوة الجارية
class QuranAudioState {
  final int? surah;
  final int? ayah;
  final bool playing;
  final bool loading;
  final String? error;

  const QuranAudioState({this.surah, this.ayah, this.playing = false, this.loading = false, this.error});

  /// هل هناك تلاوة جارية أو قيد التحميل
  bool get active => playing || loading;
}

/// تلاوة متصلة آيةً بعد آية من الآية المحددة حتى نهاية المصحف أو الإيقاف.
///
/// ملاحظات صادقة:
/// - المصدر الصوتي بثّ مباشر من everyayah.com (قارئ واحد: مشاري العفاسي)؛
///   يحتاج اتصالًا بالإنترنت، فلا يعمل دون اتصال.
/// - التطبيق لا يحوي ملفات صوتية محليًا، وتشغيل الآيات متتابع (قد يوجد
///   انقطاع قصير بين آية وأخرى أثناء تحميل التالية).
/// - المزوّد autoDispose: بإغلاق القارئ تتوقف التلاوة تلقائيًا.
class QuranAudioNotifier extends AutoDisposeNotifier<QuranAudioState> {
  static const String reciterName = 'مشاري العفاسي';
  static const String _base = 'https://everyayah.com/data/Alafasy_128kbps';

  AudioPlayer? _player;
  int _token = 0;

  @override
  QuranAudioState build() {
    ref.onDispose(() {
      _token++;
      final p = _player;
      _player = null;
      if (p != null) {
        p.stop().then((_) => p.dispose()).catchError((Object _) {});
      }
    });
    return const QuranAudioState();
  }

  static String urlFor(int surah, int ayah) =>
      '$_base/${surah.toString().padLeft(3, '0')}${ayah.toString().padLeft(3, '0')}.mp3';

  Future<void> playFrom(int surah, int ayah) async {
    final token = ++_token;
    final surahs = await ref.read(quranRepositoryProvider).getSurahList();
    if (token != _token) return;
    final counts = {for (final s in surahs) s.number: s.ayahCount};
    final player = _player ??= AudioPlayer();

    var s = surah;
    var a = ayah;
    try {
      while (token == _token) {
        state = QuranAudioState(surah: s, ayah: a, loading: true);
        await player.setUrl(urlFor(s, a));
        if (token != _token) return;

        state = QuranAudioState(surah: s, ayah: a, playing: true);
        await player.play();
        if (token != _token) return;

        // انتهى play() دون اكتمال الملف (مثلًا قاطعه اتصال هاتفي): لا نتقدم
        if (player.processingState != ProcessingState.completed) {
          state = const QuranAudioState();
          return;
        }

        final total = counts[s] ?? 0;
        if (a < total) {
          a++;
        } else if (s < 114) {
          s++;
          a = 1;
        } else {
          break;
        }
      }
      if (token == _token) state = const QuranAudioState();
    } catch (_) {
      if (token != _token) return;
      state = QuranAudioState(
        surah: s,
        ayah: a,
        error: 'تعذّر تشغيل التلاوة. تأكد من اتصالك بالإنترنت ثم أعد المحاولة',
      );
    }
  }

  Future<void> stop() async {
    _token++;
    state = const QuranAudioState();
    try {
      await _player?.stop();
    } catch (_) {}
  }
}

final quranAudioProvider =
    NotifierProvider.autoDispose<QuranAudioNotifier, QuranAudioState>(QuranAudioNotifier.new);
