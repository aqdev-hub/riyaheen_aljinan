import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../../quran/data/audio/audio_file_store.dart';
import '../../quran/domain/audio/audio_logic.dart';
import '../../quran/domain/entities/reciter.dart';
import 'halaqa_log.dart';
import 'recitation_word_timings.dart';

/// صوت الشيخ: تلاوته المسجَّلة للآية (من الملف المحمّل إن وُجد وإلا من الإنترنت).
/// ليس صوتًا مولَّدًا ولا يقول إلا القرآن؛ كلام التوجيه نصوص تعرضها الشاشة.
///
/// بعد انتهاء الآية يُوقَف المشغّل صراحةً: just_audio يُبقي playing=true بعد
/// الاكتمال فيظل ممسكًا بتركيز الصوت، وهذا قد يمنع الميكروفون من الالتقاط.
class SheikhVoice {
  AudioPlayer? _player;
  int _token = 0;
  Completer<bool>? _active;

  void _finishActive(bool value) {
    final c = _active;
    if (c != null && !c.isCompleted) c.complete(value);
  }

  /// يتلو الآية ويعيد true عند اكتمالها، وfalse عند الفشل أو الإيقاف أو الاستبدال
  Future<bool> playAyah(Reciter reciter, int surah, int ayah,
      {bool allowNetwork = true}) async {
    final token = ++_token;
    _finishActive(false);
    final player = _player ??= AudioPlayer();
    final started = DateTime.now();
    hlog(
        'VOICE', 'تشغيل $surah:$ayah بصوت ${reciter.name} (${reciter.folder})');
    try {
      final local =
          await AudioFileStore.instance.existing(reciter, surah, ayah);
      if (token != _token) {
        hlog('VOICE', 'أُلغي قبل التحميل');
        return false;
      }
      if (local != null) {
        hlog('VOICE', 'المصدر: ملف محلي ${local.path}');
        await player.setFilePath(local.path);
      } else {
        if (!allowNetwork) return false;
        final url = ayahAudioUrl(reciter.folder, surah, ayah);
        hlog('VOICE', 'المصدر: الإنترنت $url');
        await player.setUrl(url).timeout(const Duration(seconds: 20));
      }
    } on Object catch (e) {
      hlog('VOICE', 'فشل التحميل: ${e.runtimeType}: $e');
      return false;
    }
    if (token != _token) {
      hlog('VOICE', 'أُلغي بعد التحميل');
      return false;
    }
    hlog('VOICE',
        'جاهز بعد ${DateTime.now().difference(started).inMilliseconds}ms مدة=${player.duration}');

    return _playPrepared(player, token, started);
  }

  /// Plays only the timed words from the matching Husary Muallim recording.
  /// Offline use requires the correction recording to be downloaded first.
  Future<bool> playCorrection(
    int surah,
    int ayah,
    int firstWord, {
    int maxWords = 2,
    bool allowNetwork = false,
  }) async {
    final token = ++_token;
    _finishActive(false);
    final player = _player ??= AudioPlayer();
    final started = DateTime.now();
    try {
      final reciter = reciterById('husary_muallim');
      final range = await RecitationWordTimings.instance.clipRange(
        surah: surah,
        ayah: ayah,
        firstWord: firstWord,
        maxWords: maxWords,
      );
      if (range == null || range.endMs <= range.startMs || token != _token) {
        hlog('VOICE',
            'لا يوجد مقطع دقيق لكلمات التصحيح $surah:$ayah/$firstWord');
        return false;
      }
      final local =
          await AudioFileStore.instance.existing(reciter, surah, ayah);
      if (token != _token) return false;
      final UriAudioSource source;
      if (local != null) {
        source = AudioSource.file(local.path);
      } else if (allowNetwork) {
        source = AudioSource.uri(
            Uri.parse(ayahAudioUrl(reciter.folder, surah, ayah)));
      } else {
        hlog('VOICE', 'ملف التصحيح المحلي غير موجود: $surah:$ayah');
        return false;
      }
      final startMs = (range.startMs - 35).clamp(0, range.startMs).toInt();
      final endMs = range.endMs + 35;
      hlog('VOICE',
          'تشغيل تصحيح قصير $surah:$ayah كلمات=${range.wordCount} زمن=$startMs..$endMs ms');
      await player
          .setAudioSource(ClippingAudioSource(
            child: source,
            start: Duration(milliseconds: startMs),
            end: Duration(milliseconds: endMs),
          ))
          .timeout(const Duration(seconds: 20));
    } on Object catch (e) {
      hlog('VOICE', 'فشل تحميل مقطع التصحيح: ${e.runtimeType}: $e');
      return false;
    }
    return _playPrepared(player, token, started);
  }

  Future<bool> _playPrepared(
      AudioPlayer player, int token, DateTime started) async {
    if (token != _token) return false;
    hlog('VOICE',
        'جاهز بعد ${DateTime.now().difference(started).inMilliseconds}ms مدة=${player.duration}');
    final done = Completer<bool>();
    _active = done;
    final stateSub = player.processingStateStream.listen((s) {
      hlog('VOICE', 'processingState=$s');
      if (s == ProcessingState.completed && !done.isCompleted) {
        done.complete(true);
      }
    });
    final eventSub = player.playbackEventStream.listen((_) {},
        onError: (Object e, StackTrace st) {
      hlog('VOICE', 'خطأ تشغيل: $e');
      if (!done.isCompleted) done.complete(false);
    });
    player.play().catchError((Object e) {
      hlog('VOICE', 'play() فشل: $e');
      if (!done.isCompleted) done.complete(false);
    });
    final ok = await done.future;
    await stateSub.cancel();
    await eventSub.cancel();
    if (identical(_active, done)) _active = null;
    if (token == _token) {
      try {
        await player.stop();
      } on Object catch (e) {
        hlog('VOICE', 'stop() بعد الاكتمال: $e');
      }
    }
    hlog('VOICE',
        'انتهى ok=$ok الإجمالي ${DateTime.now().difference(started).inMilliseconds}ms');
    return ok && token == _token;
  }

  Future<void> stop() async {
    _token++;
    _finishActive(false);
    try {
      await _player?.stop();
    } on Object catch (e) {
      hlog('VOICE', 'stop() استثناء: $e');
    }
  }

  Future<void> dispose() async {
    await stop();
    final p = _player;
    _player = null;
    await p?.dispose();
  }
}
