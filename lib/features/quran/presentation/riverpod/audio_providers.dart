import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/audio/audio_file_store.dart';
import '../../domain/audio/audio_logic.dart';
import '../../domain/entities/reciter.dart';
import '../../domain/entities/tafsir.dart' show AyahRef;
import 'quran_providers.dart';

// ============================================================
// إعدادات الاستماع (محفوظة في SharedPreferences)
// ============================================================

/// طريقة التلاوة الأساسية (خارج وضع «تخصيص مجموعة»)
/// - once: الآية المحددة مرة واحدة ثم يتوقف
/// - repeatAyah: تكرار الآية المحددة حتى الإيقاف
/// - nextAyah: الآية ثم التي بعدها متصلًا حتى نهاية المصحف أو الإيقاف
enum AudioRepeatMode { once, repeatAyah, nextAyah }

class QuranAudioSettings {
  final String reciterId;
  final AudioRepeatMode mode;
  final int waitSeconds; // الانتظار بين الآيات (الوضع الأساسي)

  final bool groupEnabled;
  final int fromSurah;
  final int fromAyah;
  final int toSurah;
  final int toAyah;
  final int ayahRepeat; // تكرار الآية داخل المجموعة
  final int groupRepeat; // تكرار المجموعة كلها
  final int groupWaitSeconds;

  const QuranAudioSettings({
    this.reciterId = kDefaultReciterId,
    this.mode = AudioRepeatMode.nextAyah,
    this.waitSeconds = 0,
    this.groupEnabled = false,
    this.fromSurah = 1,
    this.fromAyah = 1,
    this.toSurah = 1,
    this.toAyah = 7,
    this.ayahRepeat = 1,
    this.groupRepeat = 1,
    this.groupWaitSeconds = 0,
  });

  QuranAudioSettings copyWith({
    String? reciterId,
    AudioRepeatMode? mode,
    int? waitSeconds,
    bool? groupEnabled,
    int? fromSurah,
    int? fromAyah,
    int? toSurah,
    int? toAyah,
    int? ayahRepeat,
    int? groupRepeat,
    int? groupWaitSeconds,
  }) {
    return QuranAudioSettings(
      reciterId: reciterId ?? this.reciterId,
      mode: mode ?? this.mode,
      waitSeconds: waitSeconds ?? this.waitSeconds,
      groupEnabled: groupEnabled ?? this.groupEnabled,
      fromSurah: fromSurah ?? this.fromSurah,
      fromAyah: fromAyah ?? this.fromAyah,
      toSurah: toSurah ?? this.toSurah,
      toAyah: toAyah ?? this.toAyah,
      ayahRepeat: ayahRepeat ?? this.ayahRepeat,
      groupRepeat: groupRepeat ?? this.groupRepeat,
      groupWaitSeconds: groupWaitSeconds ?? this.groupWaitSeconds,
    );
  }

  AyahRef get groupFrom => AyahRef(fromSurah, fromAyah);
  AyahRef get groupTo => AyahRef(toSurah, toAyah);

  /// المجموعة صالحة: البداية لا تتجاوز النهاية
  bool get groupValid => groupFrom.compareTo(groupTo) <= 0;
}

class QuranAudioSettingsNotifier extends Notifier<QuranAudioSettings> {
  static const _kReciter = 'audio_reciter';
  static const _kMode = 'audio_mode';
  static const _kWait = 'audio_wait';
  static const _kGroup = 'audio_group_enabled';
  static const _kFromS = 'audio_from_surah';
  static const _kFromA = 'audio_from_ayah';
  static const _kToS = 'audio_to_surah';
  static const _kToA = 'audio_to_ayah';
  static const _kAyahRep = 'audio_ayah_repeat';
  static const _kGroupRep = 'audio_group_repeat';
  static const _kGroupWait = 'audio_group_wait';

  @override
  QuranAudioSettings build() {
    Future.microtask(_load);
    return const QuranAudioSettings();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final modeIndex = prefs.getInt(_kMode) ?? AudioRepeatMode.nextAyah.index;
    state = QuranAudioSettings(
      reciterId: reciterById(prefs.getString(_kReciter) ?? kDefaultReciterId).id,
      mode: AudioRepeatMode.values[clampInt(modeIndex, 0, AudioRepeatMode.values.length - 1)],
      waitSeconds: clampInt(prefs.getInt(_kWait) ?? 0, 0, 60),
      groupEnabled: prefs.getBool(_kGroup) ?? false,
      fromSurah: clampInt(prefs.getInt(_kFromS) ?? 1, 1, 114),
      fromAyah: clampInt(prefs.getInt(_kFromA) ?? 1, 1, 286),
      toSurah: clampInt(prefs.getInt(_kToS) ?? 1, 1, 114),
      toAyah: clampInt(prefs.getInt(_kToA) ?? 7, 1, 286),
      ayahRepeat: clampInt(prefs.getInt(_kAyahRep) ?? 1, 1, 99),
      groupRepeat: clampInt(prefs.getInt(_kGroupRep) ?? 1, 1, 99),
      groupWaitSeconds: clampInt(prefs.getInt(_kGroupWait) ?? 0, 0, 60),
    );
  }

  Future<void> _save() async {
    final s = state;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kReciter, s.reciterId);
    await prefs.setInt(_kMode, s.mode.index);
    await prefs.setInt(_kWait, s.waitSeconds);
    await prefs.setBool(_kGroup, s.groupEnabled);
    await prefs.setInt(_kFromS, s.fromSurah);
    await prefs.setInt(_kFromA, s.fromAyah);
    await prefs.setInt(_kToS, s.toSurah);
    await prefs.setInt(_kToA, s.toAyah);
    await prefs.setInt(_kAyahRep, s.ayahRepeat);
    await prefs.setInt(_kGroupRep, s.groupRepeat);
    await prefs.setInt(_kGroupWait, s.groupWaitSeconds);
  }

  void update(QuranAudioSettings Function(QuranAudioSettings) change) {
    state = change(state);
    _save();
  }
}

final quranAudioSettingsProvider =
    NotifierProvider<QuranAudioSettingsNotifier, QuranAudioSettings>(QuranAudioSettingsNotifier.new);

// ============================================================
// التحميل (يستمر حتى لو أُغلقت اللوحة)
// ============================================================
class AudioDownloadState {
  final bool active;
  final int done;
  final int total;
  final String? message;
  const AudioDownloadState({this.active = false, this.done = 0, this.total = 0, this.message});
}

class AudioDownloadNotifier extends Notifier<AudioDownloadState> {
  bool _cancel = false;

  @override
  AudioDownloadState build() => const AudioDownloadState();

  Future<Map<int, int>> _counts() async {
    final surahs = await ref.read(quranRepositoryProvider).getSurahList();
    return {for (final s in surahs) s.number: s.ayahCount};
  }

  /// تحميل سورة كاملة للقارئ المختار حاليًا
  Future<void> downloadSurah(int surah) async {
    final counts = await _counts();
    final total = counts[surah];
    if (total == null) return;
    await _run(AyahRef(surah, 1), AyahRef(surah, total), counts);
  }

  /// تحميل نطاق آيات (المجموعة المخصصة)
  Future<void> downloadRange(AyahRef from, AyahRef to) async {
    await _run(from, to, await _counts());
  }

  Future<void> _run(AyahRef from, AyahRef to, Map<int, int> counts) async {
    if (state.active) return;
    final refs = ayahRange(from, to, counts);
    if (refs.isEmpty) {
      state = const AudioDownloadState(message: 'نطاق الآيات غير صالح');
      return;
    }
    final reciter = reciterById(ref.read(quranAudioSettingsProvider).reciterId);
    _cancel = false;
    state = AudioDownloadState(active: true, total: refs.length);
    final result = await AudioFileStore.instance.downloadMany(
      reciter,
      refs,
      onProgress: (done, total) => state = AudioDownloadState(active: true, done: done, total: total),
      cancelled: () => _cancel,
    );
    state = AudioDownloadState(message: _summary(result, reciter));
  }

  String _summary(AudioDownloadResult r, Reciter reciter) {
    if (r.cancelled) {
      return 'أُلغي التحميل (اكتمل ${r.downloaded + r.alreadyHad} من ${r.total} آية)';
    }
    if (r.failed > 0) {
      final hint = reciter.verified ? '' : ' (مجلد هذا القارئ غير مؤكَّد في المصدر)';
      return 'تعذّر تحميل ${r.failed} آية. تحقق من الاتصال وأعد المحاولة$hint';
    }
    if (r.downloaded == 0) return 'كل الآيات محمّلة مسبقًا';
    return 'تم تحميل ${r.downloaded} آية';
  }

  void cancel() => _cancel = true;

  void clearMessage() {
    if (!state.active && state.message != null) state = const AudioDownloadState();
  }
}

final audioDownloadProvider =
    NotifierProvider<AudioDownloadNotifier, AudioDownloadState>(AudioDownloadNotifier.new);

// ============================================================
// حالة التلاوة الجارية
// ============================================================
class QuranAudioState {
  final int? surah;
  final int? ayah;
  final bool playing;
  final bool loading;
  final bool paused;
  final bool waiting;
  final String? error;

  /// ترتيب التكرار الحالي (للعرض): تكرار الآية / تكرار المجموعة
  final int ayahRep;
  final int groupRep;

  const QuranAudioState({
    this.surah,
    this.ayah,
    this.playing = false,
    this.loading = false,
    this.paused = false,
    this.waiting = false,
    this.error,
    this.ayahRep = 1,
    this.groupRep = 1,
  });

  /// هل هناك جلسة تلاوة قائمة (تعمل، أو تحمّل، أو في انتظار، أو موقوفة مؤقتًا)
  bool get active => playing || loading || paused || waiting;
}

class _Plan {
  final AyahRef from;

  /// null = حتى نهاية المصحف
  final AyahRef? to;

  /// 0 = بلا نهاية
  final int ayahRepeat;
  final int groupRepeat;
  final int waitSeconds;

  const _Plan({
    required this.from,
    required this.to,
    required this.ayahRepeat,
    required this.groupRepeat,
    required this.waitSeconds,
  });
}

enum _Outcome { finished, cancelled, failed }

/// محرك التلاوة: يشغّل الملف المحلي إن كان محمّلًا، وإلا يبثّ من الإنترنت.
///
/// - آية بآية: انتظار اختياري بين الآيات، تكرار الآية، تكرار المجموعة.
/// - التالي/السابق يعيدان بدء الجلسة من الآية المجاورة بالإعدادات نفسها.
/// - المزوّد autoDispose: بإغلاق القارئ تتوقف التلاوة وتُحرَّر الموارد.
class QuranAudioNotifier extends AutoDisposeNotifier<QuranAudioState> {
  AudioPlayer? _player;
  int _token = 0;
  bool _paused = false;
  bool _sourceReady = false;
  Completer<void>? _interrupt;
  _Plan? _plan;
  Map<int, int> _counts = const {};

  @override
  QuranAudioState build() {
    ref.onDispose(() {
      _token++;
      _interruptNow();
      final p = _player;
      _player = null;
      if (p != null) {
        p.stop().then((_) => p.dispose()).catchError((Object _) {});
      }
    });
    return const QuranAudioState();
  }

  void _interruptNow() {
    final c = _interrupt;
    if (c != null && !c.isCompleted) c.complete();
  }

  Future<void> _ensureCounts() async {
    if (_counts.isNotEmpty) return;
    final surahs = await ref.read(quranRepositoryProvider).getSurahList();
    _counts = {for (final s in surahs) s.number: s.ayahCount};
  }

  // ----- نقاط الدخول -----

  /// يبدأ التلاوة من آية بحسب «طريقة التلاوة» في الإعدادات
  Future<void> playFrom(int surah, int ayah) async {
    final settings = ref.read(quranAudioSettingsProvider);
    final from = AyahRef(surah, ayah);
    final plan = switch (settings.mode) {
      AudioRepeatMode.once => _Plan(from: from, to: from, ayahRepeat: 1, groupRepeat: 1, waitSeconds: 0),
      AudioRepeatMode.repeatAyah =>
        _Plan(from: from, to: from, ayahRepeat: 0, groupRepeat: 1, waitSeconds: settings.waitSeconds),
      AudioRepeatMode.nextAyah =>
        _Plan(from: from, to: null, ayahRepeat: 1, groupRepeat: 1, waitSeconds: settings.waitSeconds),
    };
    await _start(plan);
  }

  /// يشغّل المجموعة المخصصة (من..إلى) بتكرار الآية والمجموعة والانتظار
  Future<void> playGroup() async {
    final s = ref.read(quranAudioSettingsProvider);
    if (!s.groupValid) return;
    await _start(_Plan(
      from: s.groupFrom,
      to: s.groupTo,
      ayahRepeat: s.ayahRepeat,
      groupRepeat: s.groupRepeat,
      waitSeconds: s.groupWaitSeconds,
    ));
  }

  Future<void> togglePause() async {
    if (!state.active) return;
    final player = _player;
    if (_paused) {
      _paused = false;
      state = _copy(paused: false, playing: !state.loading && !state.waiting);
      if (_sourceReady && player != null) unawaited(player.play());
    } else {
      _paused = true;
      state = _copy(paused: true, playing: false);
      if (_sourceReady && player != null) await player.pause();
    }
  }

  Future<void> next() => _step(forward: true);
  Future<void> previous() => _step(forward: false);

  Future<void> stop() async {
    _token++;
    _interruptNow();
    _paused = false;
    _sourceReady = false;
    state = const QuranAudioState();
    try {
      await _player?.stop();
    } on Object {
      // إيقاف مشغّل غير مهيّأ: لا شيء يُفعل
    }
  }

  // ----- داخلي -----

  QuranAudioState _copy({bool? playing, bool? paused, bool? loading, bool? waiting, String? error}) {
    return QuranAudioState(
      surah: state.surah,
      ayah: state.ayah,
      playing: playing ?? state.playing,
      loading: loading ?? state.loading,
      paused: paused ?? state.paused,
      waiting: waiting ?? state.waiting,
      error: error,
      ayahRep: state.ayahRep,
      groupRep: state.groupRep,
    );
  }

  Future<void> _step({required bool forward}) async {
    final plan = _plan;
    final s = state.surah;
    final a = state.ayah;
    if (plan == null || s == null || a == null) return;
    await _ensureCounts();
    final current = AyahRef(s, a);
    final neighbor = forward ? nextAyahRef(current, _counts) : previousAyahRef(current, _counts);
    if (neighbor == null) return;
    final single = plan.to != null && plan.to == plan.from;
    if (!single && plan.to != null && neighbor.compareTo(plan.to!) > 0) return;
    await _start(_Plan(
      from: neighbor,
      to: single ? neighbor : plan.to,
      ayahRepeat: plan.ayahRepeat,
      groupRepeat: plan.groupRepeat,
      waitSeconds: plan.waitSeconds,
    ));
  }

  Future<void> _start(_Plan plan) async {
    final token = ++_token;
    _interruptNow();
    _paused = false;
    _sourceReady = false;
    _plan = plan;
    try {
      await _player?.stop();
    } on Object {
      // لا مشغّل سابق صالح للإيقاف
    }
    await _ensureCounts();
    if (token != _token) return;
    await _runSession(token, plan);
  }

  Future<void> _runSession(int token, _Plan plan) async {
    final reciter = reciterById(ref.read(quranAudioSettingsProvider).reciterId);
    for (var g = 1; plan.groupRepeat == 0 || g <= plan.groupRepeat; g++) {
      AyahRef? cur = plan.from;
      while (cur != null) {
        for (var r = 1; plan.ayahRepeat == 0 || r <= plan.ayahRepeat; r++) {
          final outcome = await _playOne(token, cur, reciter, r, g);
          if (outcome != _Outcome.finished) return;

          final atEnd = (plan.to != null && cur == plan.to) || nextAyahRef(cur, _counts) == null;
          final lastRepeat = plan.ayahRepeat != 0 && r == plan.ayahRepeat;
          final lastGroup = plan.groupRepeat != 0 && g == plan.groupRepeat;
          final lastPlay = lastRepeat && atEnd && lastGroup;
          if (!lastPlay && plan.waitSeconds > 0) {
            if (!await _wait(token, plan.waitSeconds)) return;
          }
        }
        if (plan.to != null && cur == plan.to) break;
        cur = nextAyahRef(cur, _counts);
      }
    }
    if (token == _token) {
      _sourceReady = false;
      state = const QuranAudioState();
    }
  }

  Future<bool> _wait(int token, int seconds) async {
    state = QuranAudioState(
      surah: state.surah,
      ayah: state.ayah,
      waiting: true,
      paused: _paused,
      ayahRep: state.ayahRep,
      groupRep: state.groupRep,
    );
    var remainingMs = seconds * 1000;
    while (remainingMs > 0) {
      if (token != _token) return false;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!_paused) remainingMs -= 100;
    }
    return token == _token;
  }

  Future<_Outcome> _playOne(int token, AyahRef ref0, Reciter reciter, int ayahRep, int groupRep) async {
    final player = _player ??= AudioPlayer();
    _sourceReady = false;
    state = QuranAudioState(
      surah: ref0.surah,
      ayah: ref0.ayah,
      loading: true,
      paused: _paused,
      ayahRep: ayahRep,
      groupRep: groupRep,
    );

    var fromLocal = false;
    try {
      final local = await AudioFileStore.instance.existing(reciter, ref0.surah, ref0.ayah);
      if (token != _token) return _Outcome.cancelled;
      if (local != null) {
        fromLocal = true;
        await player.setFilePath(local.path);
      } else {
        await player.setUrl(ayahAudioUrl(reciter.folder, ref0.surah, ref0.ayah)).timeout(const Duration(seconds: 20));
      }
    } on Exception {
      if (token != _token) return _Outcome.cancelled;
      final hint = reciter.verified ? '' : ' (مجلد هذا القارئ غير مؤكَّد في المصدر، جرّب قارئًا آخر)';
      state = QuranAudioState(
        surah: ref0.surah,
        ayah: ref0.ayah,
        error: fromLocal
            ? 'تعذّر تشغيل الملف المحمّل لهذه الآية. احذفه من «إدارة الملفات المحملة» وأعد المحاولة'
            : 'تعذّر تشغيل التلاوة: لا اتصال بالإنترنت ولا ملف محمّل لهذه الآية$hint',
      );
      return _Outcome.failed;
    }
    if (token != _token) return _Outcome.cancelled;

    _sourceReady = true;
    final completed = Completer<bool>();
    final sub = player.processingStateStream.listen((s) {
      if (s == ProcessingState.completed && !completed.isCompleted) completed.complete(true);
    });
    _interrupt = Completer<void>();
    state = QuranAudioState(
      surah: ref0.surah,
      ayah: ref0.ayah,
      playing: !_paused,
      paused: _paused,
      ayahRep: ayahRep,
      groupRep: groupRep,
    );
    if (!_paused) {
      player.play().catchError((Object e) {
        if (!completed.isCompleted) completed.completeError(e);
      });
    }

    bool finished;
    try {
      finished = await Future.any<bool>([completed.future, _interrupt!.future.then((_) => false)]);
    } on Object {
      await sub.cancel();
      if (token != _token) return _Outcome.cancelled;
      state = QuranAudioState(surah: ref0.surah, ayah: ref0.ayah, error: 'انقطع تشغيل التلاوة. أعد المحاولة');
      return _Outcome.failed;
    }
    await sub.cancel();
    if (token != _token || !finished) return _Outcome.cancelled;
    return _Outcome.finished;
  }
}

final quranAudioProvider =
    NotifierProvider.autoDispose<QuranAudioNotifier, QuranAudioState>(QuranAudioNotifier.new);
