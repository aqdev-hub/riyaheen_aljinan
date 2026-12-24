import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../quran/core/tajweed_colors.dart';
import '../../quran/domain/audio/audio_logic.dart';
import '../../quran/domain/entities/reciter.dart';
import '../../quran/presentation/riverpod/quran_providers.dart';
import '../data/halaqa_log.dart';
import '../data/recitation_word_timings.dart';
import '../data/sheikh_voice.dart';
import '../data/speech_service.dart';
import '../domain/halaqa_models.dart';
import '../domain/pronunciation_tracker.dart';
import '../domain/recitation_matcher.dart';
import '../domain/scope_logic.dart';
import '../domain/tasmee_grading.dart';
import '../domain/word_tokenizer.dart';
import 'tasmee_providers.dart';

/// سقف كلمات النطاق (المطابقة تُعاد عند كل نتيجة جزئية؛ الحدّ يُبقي الاستجابة سريعة)
const int kMaxRangeWords = 260;

/// نسبة نجاح الجولة في التلقين
const double kTalqeenPassPercent = 85;

/// صمت (بعد آخر نتيجة تعرّف) تُقيَّم بعده جولة التلقين
const Duration kTalqeenSilence = Duration(seconds: 4);

/// مهلة انتظار أول كلام في جولة التلقين قبل إعادة الآية
const Duration kNoSpeechTimeout = Duration(seconds: 15);

/// مهلة بعد انتهاء صوت الشيخ قبل تشغيل الميكروفون (يتحرر تركيز الصوت)
const Duration kMicDelay = Duration(milliseconds: 450);

/// متحكم حلقة التحفيظ (آلة حالات):
///
/// تلقين: لكل آية: الشيخ يتلو ← تكرّر ← تقييم؛ بعد عدد المرات الناجحة المطلوبة
/// (آخرها من الحفظ) تنتقل للتالية؛ في النهاية «ربط» النطاق من الحفظ.
/// تسميع/ربط: تتلو النطاق من حفظك؛ عند الصمت أطول من المهلة (أو بزر «لقّنّي»)
/// يتلو الشيخ الآية التي توقفت عندها ثم تكمل.
///
/// كل خطوة تُسجَّل في [HalaqaLog] (تُنسخ بالضغط المطوّل على عنوان الشاشة).
class HalaqaController extends AutoDisposeNotifier<HalaqaState> {
  final RecitationSpeech _speech = RecitationSpeech();
  final HafsReferences _references = HafsReferences();
  PronunciationTracker? _pronunciation;
  int _pronunciationStart = 0;
  bool _usePhonemes = false;
  bool _awaitingCorrection = false;
  final Map<int, WordStatus> _phoneticIssues = {};
  final SheikhVoice _voice = SheikhVoice();
  Timer? _hesitationTimer;
  Timer? _silenceTimer;
  Timer? _noSpeechTimer;
  int _token = 0;
  bool _disposed = false;
  bool _busy = false;
  bool _spokeSinceHint = false;
  HalaqaConfig? _config;
  List<String> _heardBase = [];
  List<String> _heardCurrent = [];
  int _lastHeardCount = 0;
  String _lastTranscriptSignature = '';
  final Set<int> _prompted = {};
  DateTime _levelPushed = DateTime.fromMillisecondsSinceEpoch(0);

  // التصحيح الفوري: النطاق الحي يبدأ من كلمة عامة [_scopeStart]؛ ما قبلها مجمَّد
  int _scopeStart = 0;
  List<WordResult> _frozen = const [];
  List<ExtraWord> _frozenExtras = const [];
  final Map<int, int> _corrections = {};

  /// أقصى عدد مرات يقاطعك فيها المعلّم في الآية الواحدة (ثم يتركها تمرّ)
  static const int _maxCorrectionsPerAyah = 3;

  @override
  HalaqaState build() {
    ref.onDispose(() {
      _disposed = true;
      _token++;
      _cancelTimers();
      hlog('CTRL', 'dispose');
      _speech.dispose();
      _voice.dispose();
    });
    listenSelf((prev, next) {
      if (prev == null || prev.phase != next.phase) {
        hlog('PHASE',
            '${prev?.phase.name ?? '-'} → ${next.phase.name} | current=${next.current} successes=${next.successes}/${next.target} attempt=${next.attempt} binding=${next.binding} | ${next.message}');
      }
    });
    _speech.onSoundLevel = _onLevel;
    _speech.onVoiceActivity = _onVoiceActivity;
    _speech.onRecognitionIdle = _onRecognitionIdle;
    _speech.onPhonemesUnavailable = _onPhonemesUnavailable;
    return const HalaqaState();
  }

  // ----- أدوات -----
  TasmeeSettings get _settings => ref.read(tasmeeSettingsProvider);
  Reciter get _sheikh => reciterById(_settings.sheikhId);
  bool _alive(int token) => !_disposed && token == _token;

  void _cancelTimers() {
    _hesitationTimer?.cancel();
    _silenceTimer?.cancel();
    _noSpeechTimer?.cancel();
  }

  void _onLevel(double level) {
    if (_disposed) return;
    final now = DateTime.now();
    if (now.difference(_levelPushed).inMilliseconds < 125) return;
    _levelPushed = now;
    ref.read(micLevelProvider.notifier).state = level;
  }

  void _onVoiceActivity() {
    if (_disposed) return;
    _spokeSinceHint = true;
    if (state.phase == HalaqaPhase.listening && !_busy) {
      if (state.wholeRange) {
        _armHesitation(_token);
      } else {
        _armSilence(_token);
      }
    }
  }

  void _onRecognitionIdle() {
    if (_disposed) return;
    if (state.phase == HalaqaPhase.listening &&
        state.wholeRange &&
        !_busy &&
        _spokeSinceHint &&
        !_speech.isSpeechActive) {
      _armHesitation(_token);
    }
  }

  int get _totalWords => state.ayahs.fold(0, (n, a) => n + a.words.length);

  void _resetScope() {
    _scopeStart = 0;
    _frozen = const [];
    _frozenExtras = const [];
    _corrections.clear();
    _phoneticIssues.clear();
    _awaitingCorrection = false;
  }

  /// نتيجة النطاق الحي مضمومةً إلى المجمَّد، بفهارس عامة على كل النطاق
  MatchResult _full(MatchResult live) => mergeScope(
      frozen: _frozen,
      frozenExtras: _frozenExtras,
      live: live,
      scopeStart: _scopeStart);

  List<String> _expected() {
    if (state.wholeRange) {
      final all = [
        for (final a in state.ayahs)
          for (final w in a.words) w.norm
      ];
      return all.sublist(_scopeStart);
    }
    return [for (final w in state.ayahs[state.current].words) w.norm];
  }

  String _statusString(MatchResult m) => m.words.map((w) {
        switch (w.status) {
          case WordStatus.correct:
            return 'ص';
          case WordStatus.wrong:
            return 'خ';
          case WordStatus.missing:
            return 'ن';
          case WordStatus.pending:
            return '·';
        }
      }).join();

  void _fail(int token, String message) {
    if (!_alive(token)) return;
    hlog('FAIL', message);
    _cancelTimers();
    state = state.copyWith(
        phase: HalaqaPhase.error, error: message, message: message);
  }

  // ----- البدء -----
  Future<void> start(HalaqaConfig config) async {
    final token = ++_token;
    _cancelTimers();
    await _voice.stop();
    await _speech.stop();
    _config = config;
    _prompted.clear();
    _resetScope();
    _heardBase = [];
    _heardCurrent = [];
    _busy = false;
    _spokeSinceHint = false;
    final s = _settings;
    hlog('CTRL',
        '=== بدء حلقة: mode=${config.mode.name} من ${config.from} إلى ${config.to} showText=${config.showText} | strictness=${s.strictness.name} repeats=${s.talqeenRepeats} hesitation=${s.hesitationSeconds}s offlineOnly=${s.offlineOnly} interrupt=${s.interruptOnMistake} sheikh=${s.sheikhId}');
    state = HalaqaState(
      mode: config.mode,
      phase: HalaqaPhase.preparing,
      message: 'جارٍ تجهيز الدرس…',
      target: s.talqeenRepeats,
      textVisible: config.showText,
    );

    try {
      final repo = ref.read(quranRepositoryProvider);
      final surahs = await repo.getSurahList();
      final counts = {for (final x in surahs) x.number: x.ayahCount};
      final refs = ayahRange(config.from, config.to, counts);
      if (refs.isEmpty) {
        _fail(token, 'نطاق الآيات غير صالح: البداية بعد النهاية.');
        return;
      }

      final ayahs = <HalaqaAyah>[];
      var offset = 0;
      for (final r in refs) {
        final a = await repo.getAyah(r.surah, r.ayah);
        if (!_alive(token)) return;
        if (a == null) {
          _fail(token,
              'تعذّر تحميل الآية ${r.surah}:${r.ayah} من قاعدة البيانات.');
          return;
        }
        final words = tokenizeAyah(a.text);
        ayahs.add(HalaqaAyah(
            surah: r.surah,
            ayah: r.ayah,
            text: a.text,
            words: words,
            tajweed: a.tajweed,
            offset: offset));
        offset += words.length;
      }
      hlog('CTRL', 'حُمّلت ${ayahs.length} آية، $offset كلمة');
      if (offset > kMaxRangeWords) {
        _fail(token,
            'النطاق كبير ($offset كلمة). اختر نطاقًا لا يتجاوز $kMaxRangeWords كلمة ليبقى التقييم سريعًا.');
        return;
      }

      await _references.load();
      if (!_alive(token)) return;

      final init = await _speech.init(onNotice: (message) {
        hlog('ASR', message);
        if (_alive(token)) state = state.copyWith(message: message);
      });
      if (!_alive(token)) return;
      if (init == SpeechInit.unavailable) {
        _fail(token, 'محرك التعرف المحلي الحالي غير متاح.');
        return;
      }
      if (init == SpeechInit.noArabic) {
        _fail(token,
            'التعرف العربي غير متاح في محرك هذا الجهاز؛ لن نستخدم خدمة سحابية بديلة.');
        return;
      }

      state = state.copyWith(
        ayahs: ayahs,
        phase: HalaqaPhase.ready,
        message: config.mode == HalaqaMode.tasmee
            ? 'اضغط الميكروفون وسمّع. إن تعثّرت أكثر من ${s.hesitationSeconds} ثوانٍ لقّنتك.'
            : 'سنبدأ بالتلقين: اسمع من الشيخ ثم كرّر.',
      );
      if (!_speech.hasVowelAnalysis) {
        state = state.copyWith(
          message:
              'فحص الحركات غير متاح حاليًا. سيقتصر التسميع على مطابقة الكلمات.',
        );
      }
      if (config.mode == HalaqaMode.talqeen) await _talqeenAyah(token, 0);
    } on Exception catch (e) {
      hlog('CTRL', 'استثناء أثناء التجهيز: $e');
      _fail(token, 'حدث خطأ أثناء تجهيز الدرس. أعد المحاولة.');
    }
  }

  // ----- الاستماع إلى الطالب -----
  Future<void> _listen(int token) async {
    if (!_alive(token)) return;
    _busy = false;
    _lastHeardCount = _heardBase.length;
    _lastTranscriptSignature = '';
    final allReferences = [
      for (final a in state.ayahs) ..._referenceWords(a),
    ];
    _usePhonemes = _speech.hasVowelAnalysis &&
        allReferences.every((word) => word.isNotEmpty);
    state = state.copyWith(phonemeTracking: _usePhonemes);
    if (_usePhonemes) {
      final a = state.ayahs[state.current];
      final origin = state.wholeRange ? _scopeStart : a.offset;
      final end = state.wholeRange
          ? allReferences.length
          : a.offset + a.words.length;
      _pronunciationStart = (origin + _heardBase.length).clamp(origin, end);
      _pronunciation = PronunciationTracker(
          allReferences.sublist(_pronunciationStart, end));
    } else if (state.wholeRange) {
      final base = matchRecitation(
        expectedNorm: _expected(),
        heardNorm: _heardBase,
        strictness: _settings.strictness,
      ).cursor;
      _pronunciationStart = (_scopeStart + base).clamp(0, allReferences.length);
      _pronunciation = PronunciationTracker(
          allReferences.skip(_pronunciationStart).toList());
    } else {
      final a = state.ayahs[state.current];
      final base = matchRecitation(
        expectedNorm: [for (final w in a.words) w.norm],
        heardNorm: _heardBase,
        strictness: _settings.strictness,
      ).cursor;
      _pronunciationStart =
          (a.offset + base).clamp(a.offset, a.offset + a.words.length);
      _pronunciation = PronunciationTracker(
        allReferences.sublist(_pronunciationStart, a.offset + a.words.length),
      );
    }
    _speech.onPhonemes = (ids, margins) => _onPhonemes(token, ids, margins);
    await _speech.start(
      onTranscript: (t) => _onTranscript(token, t),
      onFatal: (m) => _fail(token, m),
      onNotice: (m) {
        hlog('NOTICE', m);
        if (_alive(token)) state = state.copyWith(message: m);
      },
    );
    if (!_alive(token)) return;
    if (state.wholeRange) {
      if (_spokeSinceHint) _armHesitation(token);
    } else {
      _armNoSpeech(token);
    }
  }

  List<String> _referenceWords(HalaqaAyah a) {
    final words = _references.words(a.surah, a.ayah);
    // Never use a reference whose word boundaries disagree with the reader.
    return words.length == a.words.length
        ? words
        : List<String>.filled(a.words.length, '');
  }

  Future<String> _correctionPhrase(HalaqaAyah a, int word) async {
    var count = 1;
    try {
      final range = await RecitationWordTimings.instance.clipRange(
          surah: a.surah, ayah: a.ayah, firstWord: word);
      count = range?.wordCount ?? 1;
    } on Object catch (e) {
      hlog('VOICE', 'تعذّر تحميل توقيت التصحيح: $e');
    }
    return a.words.skip(word).take(count).map((w) => w.text).join(' ');
  }

  MatchResult _phoneticLive({bool finalize = false}) {
    final a = state.ayahs[state.current];
    final origin = state.wholeRange ? _scopeStart : a.offset;
    final end = state.wholeRange ? _totalWords : a.offset + a.words.length;
    final cursor = _pronunciationStart - origin + (_pronunciation?.cursor ?? 0);
    return matchPronunciation(
      length: end - origin,
      cursor: cursor,
      issues: {
        for (final e in _phoneticIssues.entries)
          if (e.key >= origin && e.key < end) e.key - origin: e.value,
      },
      finalize: finalize,
    );
  }

  void _onPhonemesUnavailable() {
    if (!_usePhonemes || _disposed || state.ayahs.isEmpty) {
      return;
    }
    final live = _phoneticLive();
    _heardBase = _expected().take(live.cursor).toList();
    _heardCurrent = [];
    _usePhonemes = false;
    state = state.copyWith(phonemeTracking: false);
  }

  void _onPhonemes(int token, List<int> ids, List<double> margins) {
    if (!_alive(token) ||
        !_usePhonemes ||
        state.phase != HalaqaPhase.listening) {
      return;
    }
    final previous = _pronunciation?.cursor ?? 0;
    final issue = _pronunciation?.add(ids, margins);
    if (issue != null) {
      final global = _pronunciationStart + issue.word;
      if (global >= _totalWords) return;
      final index = ayahIndexForWord(state.ayahs, global);
      hlog('PHONEMES', 'اختلاف صوتي في الكلمة $global (${issue.kind.name})');
      if (!_busy && _settings.interruptOnMistake &&
          (_corrections[index] ?? 0) < _maxCorrectionsPerAyah) {
        if (state.wholeRange) {
          _correctMistake(token, pronunciationWord: global - _scopeStart,
              pronunciationKind: issue.kind);
        } else {
          _correctTalqeenPronunciation(token, global);
        }
        return;
      }
      _phoneticIssues[global] = issue.kind == PronunciationIssueKind.missing
          ? WordStatus.missing : WordStatus.wrong;
    }
    if (issue == null && previous == (_pronunciation?.cursor ?? 0)) return;
    final live = _phoneticLive();
    final shown = state.wholeRange ? _full(live) : live;
    final current = state.wholeRange && _totalWords > 0
        ? ayahIndexForWord(state.ayahs, shown.cursor < _totalWords
            ? shown.cursor : _totalWords - 1)
        : state.current;
    var message = state.message;
    if (_awaitingCorrection && (_pronunciation?.cursor ?? 0) > 0) {
      _awaitingCorrection = false;
      message = 'أكمل التسميع، وأنا أتابعك';
    }
    if (state.wholeRange && live.complete) {
      _hesitationTimer?.cancel();
      message = 'وصلتُ إلى نهاية النطاق حسب الصوت، راجع آخر آية ثم اضغط «إنهاء».';
    }
    state = state.copyWith(match: shown, current: current, message: message);
  }

  Future<void> _correctTalqeenPronunciation(int token, int global) async {
    _busy = true;
    _cancelTimers();
    await _speech.stop(discardPending: true);
    if (!_alive(token)) return;
    final a = state.ayahs[state.current];
    final k = global - a.offset;
    if (k < 0 || k >= a.words.length) {
      await _listen(token);
      return;
    }
    final phrase = await _correctionPhrase(a, k);
    if (!_alive(token)) return;
    _heardBase = [for (final w in a.words.take(k)) w.norm];
    _heardCurrent = [];
    _spokeSinceHint = false;
    _phoneticIssues.removeWhere((word, _) => word >= global);
    _awaitingCorrection = true;
    _corrections[state.current] = (_corrections[state.current] ?? 0) + 1;
    state = state.copyWith(
      phase: HalaqaPhase.hesitating,
      corrections: _corrections.values.fold<int>(0, (a, b) => a + b),
      message: 'اضبط النطق: «$phrase»',
    );
    final played = await _voice.playCorrection(a.surah, a.ayah, k,
        maxWords: 2, allowNetwork: !_settings.offlineOnly);
    if (!_alive(token)) return;
    if (played) await Future<void>.delayed(kMicDelay);
    if (!_alive(token)) return;
    state = state.copyWith(
        phase: HalaqaPhase.listening, message: 'كرّر «$phrase» ثم أكمل');
    await _listen(token);
  }

  void _onTranscript(int token, String transcript) {
    if (_usePhonemes) return;
    if (!_alive(token) || state.phase != HalaqaPhase.listening) {
      hlog('CTRL',
          'تجاهل نتيجة تعرّف (الحالة ${state.phase.name}): "$transcript"');
      return;
    }
    // Recognition callbacks can revise the current phrase or emit an empty
    // interim hypothesis. Keep the last phrase and only re-evaluate on growth
    // or when a previously empty hypothesis becomes useful.
    final parsed = heardWords(transcript);
    if (parsed.isNotEmpty) _heardCurrent = parsed;
    final signature = _heardCurrent.join(' ');
    if (signature == _lastTranscriptSignature) {
      hlog('MATCH', 'فرضية غير جديدة؛ نحتفظ بالمؤشر الحالي: "$signature"');
      return;
    }
    _lastTranscriptSignature = signature;
    final heard = [..._heardBase, ..._heardCurrent];
    final expected = _expected();
    final m = matchRecitation(
        expectedNorm: expected,
        heardNorm: heard,
        strictness: _settings.strictness,
        finalize: false);
    final progressed = heard.length > _lastHeardCount;
    _lastHeardCount = heard.length;
    hlog('MATCH',
        'سُمع ${heard.length} كلمة | مؤشر=${m.cursor}/${expected.length} صحيح=${m.correct} خطأ=${m.wrong} ناقص=${m.missing} زائد=${m.extras.length} | ${_statusString(m)}');

    var current = state.current;
    var shown = m;
    if (state.wholeRange) {
      shown = _full(m);
      final total = _totalWords;
      if (total > 0) {
        current = ayahIndexForWord(
            state.ayahs, shown.cursor < total ? shown.cursor : total - 1);
      }
    }
    state = state.copyWith(match: shown, current: current, heard: transcript);

    if (_busy) {
      hlog('CTRL', 'نتيجة أثناء تجهيز التلقين؛ حُدّثت المطابقة: "$transcript"');
      return;
    }

    if (state.wholeRange && _settings.interruptOnMistake) {
      final k = _firstConfirmedMistake(m);
      if (k != null) {
        _correctMistake(token);
        return;
      }
    }

    if (m.complete && heard.isNotEmpty && transcript.trim().isNotEmpty) {
      if (state.wholeRange) {
        hlog(
            'CTRL', 'وصل التعرف إلى نهاية النطاق؛ بقي الإنهاء اليدوي للمراجعة');
        _hesitationTimer?.cancel();
        state = state.copyWith(
            message:
                'وصلتُ إلى نهاية النطاق حسب الصوت؛ راجع آخر آية ثم اضغط «إنهاء».');
      } else {
        // A decoded prefix may already resemble the whole ayah. Wait for
        // the reader to stop before evaluating the repetition.
        _armSilence(token);
      }
      return;
    }
    if (state.wholeRange) {
      if (progressed) _armHesitation(token);
    } else {
      // أي نتيجة جديدة تُعيد عدّ الصمت قبل تقييم الجولة
      _armSilence(token);
    }
  }

  void _armHesitation(int token) {
    _hesitationTimer?.cancel();
    if (!_spokeSinceHint || state.match?.complete == true) return;
    _hesitationTimer = Timer(
        Duration(seconds: _settings.hesitationSeconds), () => _prompt(token));
  }

  void _armSilence(int token) {
    _silenceTimer?.cancel();
    _silenceTimer = Timer(kTalqeenSilence, () {
      hlog('TIMER',
          'انتهى الصمت (${kTalqeenSilence.inSeconds}ث) بعد آخر نتيجة → تقييم الجولة');
      _evaluateTalqeen(token);
    });
  }

  void _armNoSpeech(int token) {
    _noSpeechTimer?.cancel();
    _noSpeechTimer = Timer(kNoSpeechTimeout, () async {
      if (!_alive(token) || state.phase != HalaqaPhase.listening) return;
      final heardCount = _heardBase.length + _heardCurrent.length;
      if (heardCount > 0) return;
      if (!_speech.isListening) {
        hlog('TIMER',
            'لم يُسمع كلام لكن المتعرّف غير مُنصت (isListening=false): أنتظر ولا أعيد الآية');
        _armNoSpeech(token);
        return;
      }
      hlog('TIMER',
          'لا كلام منذ ${kNoSpeechTimeout.inSeconds}ث والمتعرّف يُنصت → إعادة الآية');
      _busy = true;
      _cancelTimers();
      await _speech.stop();
      if (!_alive(token)) return;
      state = state.copyWith(message: 'لم أسمع صوتك، سأعيد عليك الآية');
      await _talqeenRound(token);
    });
  }

  // ----- التسميع -----
  Future<void> beginTasmee() async {
    if (state.phase != HalaqaPhase.ready) return;
    final token = _token;
    _heardBase = [];
    _heardCurrent = [];
    _spokeSinceHint = false;
    _prompted.clear();
    _resetScope();
    hlog('CTRL', 'beginTasmee (binding=${state.binding})');
    state = state.copyWith(
        phase: HalaqaPhase.listening,
        clearMatch: true,
        hints: 0,
        corrections: 0,
        heard: '',
        message: 'سمّع، وأنا أُنصت إليك');
    await _listen(token);
  }

  /// زر «لقّنّي»: يتلو الشيخ الآية التي توقفت عندها
  Future<void> requestHint() async {
    if (state.phase == HalaqaPhase.listening && state.wholeRange) {
      await _prompt(_token, manual: true);
    }
  }

  Future<void> _prompt(int token, {bool manual = false}) async {
    if (!_alive(token) ||
        state.phase != HalaqaPhase.listening ||
        !state.wholeRange ||
        _busy) {
      return;
    }
    if (!manual && state.match?.complete == true) {
      _hesitationTimer?.cancel();
      return;
    }
    if (!manual && !_speech.isListening) {
      // المتعرّف لا يُنصت أصلًا (مشغول/متوقف): التلقين الآلي هنا يقطع الاستماع بلا سبب
      hlog('TIMER',
          'مهلة التردد انتهت لكن المتعرّف غير مُنصت (isListening=false): تأجيل التلقين');
      _armHesitation(token);
      return;
    }
    if (!manual && _speech.isProcessing) {
      hlog('TIMER',
          'انتهت المهلة أثناء تحليل الصوت؛ تأجيل التلقين حتى وصول النتيجة');
      _armHesitation(token);
      return;
    }
    if (!manual && !_spokeSinceHint) {
      hlog('TIMER', 'لا يوجد كلام جديد بعد آخر تلقين؛ لن أكرر الآية آليًا');
      _armHesitation(token);
      return;
    }
    hlog(
        'TIMER',
        manual
            ? 'زر لقّنّي'
            : 'انتهت مهلة التردد (${_settings.hesitationSeconds}ث) → تلقين');
    _busy = true;
    _cancelTimers();
    await _speech.stop();
    if (!_alive(token)) return;

    // A VAD chunk can finish just as the timer fires. Reconcile that final
    // result before either correcting an error or selecting a hesitation hint.
    if (_usePhonemes) {
      final live = _phoneticLive();
      final shown = _full(live);
      final total = _totalWords;
      state = state.copyWith(
        match: shown,
        current: ayahIndexForWord(state.ayahs,
            shown.cursor < total ? shown.cursor : total - 1),
      );
      _heardBase = _expected().take(live.cursor).toList();
      if (live.complete && !manual) {
        _busy = false;
        state = state.copyWith(
            message: 'وصلتُ إلى نهاية النطاق حسب الصوت، راجع آخر آية ثم اضغط «إنهاء».');
        await _listen(token);
        return;
      }
    } else if (_heardCurrent.isNotEmpty) {
      final heard = [..._heardBase, ..._heardCurrent];
      final expected = _expected();
      final live = matchRecitation(
        expectedNorm: expected,
        heardNorm: heard,
        strictness: _settings.strictness,
        finalize: false,
      );
      final shown = state.wholeRange ? _full(live) : live;
      final total = _totalWords;
      final current = total == 0
          ? state.current
          : ayahIndexForWord(
              state.ayahs, shown.cursor < total ? shown.cursor : total - 1);
      state = state.copyWith(
        match: shown,
        current: current,
        heard: _heardCurrent.join(' '),
      );
      _lastHeardCount = heard.length;
      if (_settings.interruptOnMistake) {
        final mistake = _firstConfirmedMistake(live);
        if (mistake != null) {
          _busy = false;
          await _correctMistake(token);
          return;
        }
      }
      if (live.complete && heard.isNotEmpty && !manual) {
        _busy = false;
        hlog('CTRL',
            'اكتمل النص المتوقع أثناء انتظار التلقين؛ أبقي الجلسة مفتوحة للمراجعة');
        state = state.copyWith(
            message:
                'وصلتُ إلى نهاية النطاق حسب الصوت؛ راجع آخر آية ثم اضغط «إنهاء».');
        _heardBase = [..._heardBase, ..._heardCurrent];
        _heardCurrent = [];
        await _listen(token);
        return;
      }
    }

    if (!_usePhonemes) _heardBase = [..._heardBase, ..._heardCurrent];
    _heardCurrent = [];
    _spokeSinceHint = false;

    final total = _totalWords;
    final cursor =
        (state.match?.cursor ?? 0).clamp(0, total > 0 ? total - 1 : 0);
    final idx = ayahIndexForWord(state.ayahs, cursor);
    _prompted.add(idx);
    final a = state.ayahs[idx];
    state = state.copyWith(
      phase: HalaqaPhase.hesitating,
      current: idx,
      hints: state.hints + 1,
      message: manual
          ? 'اسمع الآية، ثم أكمل من حيث وقفت'
          : 'تردّدتَ؛ اسمع الآية ثم أكمل من حيث وقفت',
    );
    final ok = await _voice.playAyah(_sheikh, a.surah, a.ayah,
        allowNetwork: !_settings.offlineOnly);
    if (!_alive(token)) return;
    await Future<void>.delayed(kMicDelay);
    if (!_alive(token)) return;
    state = state.copyWith(
      phase: HalaqaPhase.listening,
      message: ok
          ? 'أكمل من حيث توقفت'
          : 'تعذّر تشغيل صوت الشيخ (لا إنترنت ولا ملف محمّل). أكمل من حفظك',
    );
    await _listen(token);
  }

  /// أول موضع خاطئ/ناقص يؤكده سياق كلمتين صحيحتين تاليتين، ما لم تستنفد الآية
  /// حدّ المقاطعات.
  int? _firstConfirmedMistake(MatchResult m) {
    return firstConfirmedMistake(
      m,
      skip: (i) =>
          (_corrections[ayahIndexForWord(state.ayahs, _scopeStart + i)] ?? 0) >=
          _maxCorrectionsPerAyah,
    );
  }

  /// المعلّم يصحح موضع الخطأ بكلمة أو كلمتين، ثم تتابع من هذا الموضع.
  /// ما قبل الخطأ يُجمَّد بنتيجته، وتُحتسب المقاطعة ضمن درجة الآية.
  Future<void> _correctMistake(int token, {
    int? pronunciationWord,
    PronunciationIssueKind? pronunciationKind,
  }) async {
    if (!_alive(token) || _busy || state.phase != HalaqaPhase.listening) return;
    _busy = true;
    _cancelTimers();
    await _speech.stop(discardPending: pronunciationWord != null);
    if (!_alive(token)) return;

    final heard = [..._heardBase, ..._heardCurrent];
    final expected = _expected();
    final live = matchRecitation(
      expectedNorm: expected,
      heardNorm: heard,
      strictness: _settings.strictness,
      finalize: false,
    );
    final k = pronunciationWord ?? _firstConfirmedMistake(live);
    final latestFull = _full(live);
    if (k == null) {
      // The non-streaming decoder can revise its final phrase after stop.
      // Resume without interrupting if the mismatch was withdrawn.
      final total = _totalWords;
      final current = total == 0
          ? state.current
          : ayahIndexForWord(state.ayahs,
              latestFull.cursor < total ? latestFull.cursor : total - 1);
      state = state.copyWith(match: latestFull, current: current);
      _heardBase = [..._heardBase, ..._heardCurrent];
      _heardCurrent = [];
      _busy = false;
      await _listen(token);
      return;
    }

    final globalK = _scopeStart + k;
    final idx = ayahIndexForWord(state.ayahs, globalK);
    final a = state.ayahs[idx];
    final wordIndexInAyah = globalK - a.offset;
    final correctionPhrase = await _correctionPhrase(a, wordIndexInAyah);
    if (!_alive(token)) return;
    final status = pronunciationKind?.name ?? latestFull.words[globalK].status.name;
    hlog('CORRECT',
        'خطأ مؤكَّد ($status) في «$correctionPhrase» من الآية ${a.surah}:${a.ayah}؛ تصحيح موضعي');

    final total = _totalWords;
    _frozen = pronunciationWord == null
        ? latestFull.words.sublist(0, globalK)
        : [
            ..._frozen,
            for (var i = 0; i < k; i++)
              WordResult(_phoneticIssues[_scopeStart + i] ??
                  WordStatus.correct, expected[i]),
          ];
    _frozenExtras = [
      for (final e in (pronunciationWord == null ? latestFull.extras : _frozenExtras))
        if (e.afterIndex < globalK) e
    ];
    if (pronunciationWord != null) {
      _phoneticIssues.removeWhere((word, _) => word >= globalK);
      _awaitingCorrection = true;
    }
    _scopeStart = globalK;
    _heardBase = [];
    _heardCurrent = [];
    _spokeSinceHint = false;
    _prompted.add(idx);
    _corrections[idx] = (_corrections[idx] ?? 0) + 1;
    final totalCorrections = _corrections.values.fold(0, (x, y) => x + y);

    state = state.copyWith(
      phase: HalaqaPhase.hesitating,
      current: idx,
      corrections: totalCorrections,
      match: MatchResult(
        [
          ..._frozen,
          ...List<WordResult>.filled(
              total - globalK, const WordResult(WordStatus.pending))
        ],
        _frozenExtras,
        globalK,
      ),
      heard: '',
      message: 'التصحيح: «$correctionPhrase»',
    );
    final played = await _voice.playCorrection(
      a.surah,
      a.ayah,
      wordIndexInAyah,
      maxWords: 2,
      allowNetwork: !_settings.offlineOnly,
    );
    if (!_alive(token)) return;
    if (played) await Future<void>.delayed(kMicDelay);
    if (!_alive(token)) return;
    state = state.copyWith(
      phase: HalaqaPhase.listening,
      message: played
          ? 'اسمع التصحيح «$correctionPhrase» ثم كرره وأكمل من هنا'
          : 'التصحيح «$correctionPhrase»؛ كرره وأكمل من هذا الموضع',
    );
    await _listen(token);
  }

  Future<void> finish() async {
    final token = _token;
    if (state.phase != HalaqaPhase.listening) return;
    hlog('CTRL', 'زر إنهاء');
    if (state.wholeRange) {
      await _finish(token);
    } else {
      await _evaluateTalqeen(token);
    }
  }

  Future<void> _finish(int token) async {
    if (!_alive(token) || state.phase != HalaqaPhase.listening || _busy) return;
    _busy = true;
    _cancelTimers();
    await _speech.stop();
    if (!_alive(token)) return;
    final heard = [..._heardBase, ..._heardCurrent];
    if (_usePhonemes ? !_spokeSinceHint && _scopeStart == 0 : heard.isEmpty) {
      hlog('CTRL', 'إنهاء بلا أي كلام مسموع');
      state = state.copyWith(
          phase: HalaqaPhase.ready,
          clearMatch: true,
          message: 'لم أسمع شيئًا. اضغط الميكروفون وسمّع من جديد.');
      return;
    }
    final expected = _expected();
    final live = _usePhonemes
        ? _phoneticLive(finalize: true)
        : matchRecitation(
            expectedNorm: expected,
            heardNorm: heard,
            strictness: _settings.strictness,
            finalize: true);
    final m = _full(live);
    hlog('FINAL', 'المتوقع (من الكلمة $_scopeStart): ${expected.join(' ')}');
    hlog('FINAL', _usePhonemes
        ? 'المتابعة الصوتية: مؤشر=${live.cursor}/${live.total}'
        : 'المسموع: ${heard.join(' ')}');
    hlog('FINAL',
        'النتيجة: ${_statusString(m)} صحيح=${m.correct} خطأ=${m.wrong} ناقص=${m.missing} زائد=${m.extras.length}');
    final report = buildHalaqaReport(
      config: _config!,
      ayahs: state.ayahs,
      match: m,
      hints: state.hints,
      prompted: _prompted,
      ruleLabel: TajweedColors.labelFor,
      fromTalqeen: state.binding,
      corrections: Map<int, int>.of(_corrections),
    );
    hlog('FINAL', 'تصحيحات المعلّم: $_corrections');
    hlog('FINAL',
        'الدرجة ${report.percent.toStringAsFixed(1)} التقدير ${report.grade.label} تلقينات=${report.hints}');
    await ref
        .read(memorizationProvider.notifier)
        .record(report.scores, talqeen: state.binding);
    if (!_alive(token)) return;
    state = state.copyWith(
        phase: HalaqaPhase.finished,
        match: m,
        report: report,
        message: report.grade.comment);
  }

  // ----- التلقين -----
  Future<void> _talqeenAyah(int token, int index) async {
    state = state.copyWith(
        current: index, successes: 0, attempt: 0, binding: false);
    await _talqeenRound(token);
  }

  Future<void> _talqeenRound(int token) async {
    if (!_alive(token)) return;
    final a = state.ayahs[state.current];
    final target = _settings.talqeenRepeats;
    final fromMemory = target >= 2 && state.successes >= target - 1;
    state = state.copyWith(
      phase: HalaqaPhase.sheikhReciting,
      attempt: state.attempt + 1,
      target: target,
      textVisible: !fromMemory,
      clearMatch: true,
      heard: '',
      message: fromMemory
          ? 'اسمع الآية، ثم كرّرها هذه المرة من حفظك'
          : 'اسمع الآية، ثم كرّرها بعد الشيخ',
    );
    final ok = await _voice.playAyah(_sheikh, a.surah, a.ayah,
        allowNetwork: !_settings.offlineOnly);
    if (!_alive(token)) return;
    if (!ok) {
      _fail(token,
          'تعذّر تشغيل صوت الشيخ: لا اتصال بالإنترنت ولا ملف محمّل لهذه الآية. حمّل الدرس من شاشة التسميع أو اتصل بالإنترنت.');
      return;
    }
    await Future<void>.delayed(kMicDelay);
    if (!_alive(token)) return;
    _heardBase = [];
    _heardCurrent = [];
    _spokeSinceHint = false;
    _awaitingCorrection = false;
    _phoneticIssues.removeWhere((word, _) =>
        word >= a.offset && word < a.offset + a.words.length);
    state =
        state.copyWith(phase: HalaqaPhase.listening, message: 'الآن كرّرها');
    await _listen(token);
  }

  Future<void> _evaluateTalqeen(int token) async {
    if (!_alive(token) ||
        state.phase != HalaqaPhase.listening ||
        state.wholeRange ||
        _busy) {
      return;
    }
    _busy = true;
    _cancelTimers();
    await _speech.stop();
    if (!_alive(token)) return;

    final heard = [..._heardBase, ..._heardCurrent];
    if (_usePhonemes ? !_spokeSinceHint : heard.isEmpty) {
      hlog('CTRL', 'تقييم جولة بلا كلام مسموع → إعادة الآية');
      state = state.copyWith(message: 'لم أسمع صوتك، سأعيد عليك الآية');
      await _talqeenRound(token);
      return;
    }
    final expected = _expected();
    final m = _usePhonemes
        ? _phoneticLive(finalize: true)
        : matchRecitation(
            expectedNorm: expected,
            heardNorm: heard,
            strictness: _settings.strictness,
            finalize: true);
    final percent =
        m.total == 0 ? 0.0 : m.correct / m.total * 100 - m.extras.length * 1.5;
    final passed = percent >= kTalqeenPassPercent;
    final successes = state.successes + (passed ? 1 : 0);
    final target = _settings.talqeenRepeats;
    hlog('EVAL',
        'آية ${state.ayahs[state.current].surah}:${state.ayahs[state.current].ayah} المتوقع: ${expected.join(' ')}');
    hlog('EVAL', _usePhonemes
        ? 'المتابعة الصوتية: مؤشر=${m.cursor}/${m.total}'
        : 'المسموع: ${heard.join(' ')}');
    hlog('EVAL',
        'النتيجة: ${_statusString(m)} نسبة=${percent.toStringAsFixed(1)} (الحد $kTalqeenPassPercent) نجاح=$passed النجاحات=$successes/$target');
    state = state.copyWith(
      phase: HalaqaPhase.feedback,
      match: m,
      successes: successes,
      message: passed
          ? (successes >= target
              ? 'أحسنت، ثبتت الآية'
              : 'أحسنت ($successes من $target)، لنعد مرة أخرى')
          : 'في الآية مواضع تحتاج ضبطًا (ملوّنة)؛ اسمعها من الشيخ وأعد',
    );
    await Future<void>.delayed(const Duration(milliseconds: 2200));
    if (!_alive(token)) return;
    if (successes >= target) {
      await _nextTalqeenAyah(token);
    } else {
      await _talqeenRound(token);
    }
  }

  Future<void> _nextTalqeenAyah(int token) async {
    if (!_alive(token)) return;
    if (state.current + 1 < state.ayahs.length) {
      await _talqeenAyah(token, state.current + 1);
      return;
    }
    // ربط النطاق كله من الحفظ
    _prompted.clear();
    _resetScope();
    _heardBase = [];
    _heardCurrent = [];
    state = state.copyWith(
      binding: true,
      phase: HalaqaPhase.ready,
      textVisible: false,
      clearMatch: true,
      current: 0,
      hints: 0,
      heard: '',
      message: 'الآن اربط الآيات كلها من حفظك. اضغط الميكروفون وابدأ.',
    );
  }

  /// تخطّي الآية الجارية في التلقين (تبقى ضمن الربط النهائي)
  Future<void> skipAyah() async {
    if (state.mode != HalaqaMode.talqeen ||
        state.binding ||
        state.phase == HalaqaPhase.error ||
        state.phase == HalaqaPhase.finished) {
      return;
    }
    hlog('CTRL', 'زر تخطّي');
    final token = ++_token;
    _cancelTimers();
    await _voice.stop();
    await _speech.stop();
    await _nextTalqeenAyah(token);
  }

  /// إنهاء الجلسة (مغادرة الشاشة)
  Future<void> abort() async {
    hlog('CTRL', 'abort (مغادرة الشاشة)');
    _token++;
    _cancelTimers();
    await _voice.stop();
    await _speech.stop();
  }
}

final halaqaControllerProvider =
    NotifierProvider.autoDispose<HalaqaController, HalaqaState>(
        HalaqaController.new);
