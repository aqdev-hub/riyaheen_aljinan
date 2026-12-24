import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'halaqa_log.dart';
import 'phoneme_service.dart';

enum SpeechInit { ready, unavailable, noArabic }

/// Local Quran recognition based on Abdou/quran-asr-small (Zipformer CTC).
/// Audio never leaves the device. Recognition happens on complete utterances
/// separated by silence; the model is non-streaming and has no confidence API.
class RecitationSpeech {
  RecitationSpeech() {
    _phonemes.onUnavailable = () {
      _vowelsReady = false;
      _onNotice?.call('تعذّر فحص الحركات. سيستمر فحص الكلمات فقط.');
      onPhonemesUnavailable?.call();
    };
  }

  static const int _sampleRate = 16000;
  static const int _frameSamples = 320; // 20 ms
  static const int _silenceFrames =
      60; // 1.2 s; keep pauses inside a recited phrase
  // CTC is non-streaming; cap each decode to keep corrections timely even
  // when the reader does not pause between ayahs.
  static const int _maxUtteranceSamples = _sampleRate * 4;
  static const int _boundaryOverlapSamples = _sampleRate;
  static const int _preRollSamples = _sampleRate ~/ 2;
  static const String modelRevision =
      '0c2744b9d70aaf45ba574c30c5d318c575258e66';
  static const int modelBytes = 36081762;
  static const String modelSha256 =
      '88f9df290d57b8890275d79187b77515aeeb12626a42bc76cbd0f8bfcaff00f0';
  static const String tokensSha256 =
      '75b53814499cee84a07c7b7a318524d30bcaf84273c0f8b28a04176023e8c74f';
  static const String _baseUrl =
      'https://huggingface.co/Abdou/quran-asr-small/resolve/$modelRevision';

  final AudioRecorder _recorder = AudioRecorder();
  final PhonemeSpeech _phonemes = PhonemeSpeech();
  _AsrWorker? _worker;
  StreamSubscription<Uint8List>? _audioSub;
  bool _recording = false;
  bool _initializing = false;
  bool _disposed = false;
  final List<double> _utterance = [];
  final List<double> _preRoll = [];
  final List<String> _transcriptWords = [];
  int _quietFrames = 0;
  bool _inSpeech = false;
  int? _pendingLowByte;
  Future<void> _decodeQueue = Future<void>.value();
  bool _mergeNextOverlap = false;
  int _resultCount = 0;
  int _pendingDecodes = 0;
  int _generation = 0;
  DateTime _lastVoiceActivityNotice = DateTime.fromMillisecondsSinceEpoch(0);

  bool offlineOnly = true;
  void Function(double level)? onSoundLevel;
  void Function()? onVoiceActivity;
  void Function()? onRecognitionIdle;
  void Function()? onPhonemesUnavailable;
  void Function(List<int>, List<double>)? get onPhonemes => _phonemes.onTokens;
  set onPhonemes(void Function(List<int>, List<double>)? value) =>
      _phonemes.onTokens = value;
  bool get hasVowelAnalysis => _vowelsReady;
  bool _vowelsReady = false;
  void Function(String transcript)? _onTranscript;
  void Function(String message)? _onFatal;
  void Function(String message)? _onNotice;

  String get transcript => _transcriptWords.join(' ');
  bool get isListening => _recording;
  bool get isProcessing => _pendingDecodes > 0;
  bool get isSpeechActive => _inSpeech;
  static const int estimatedDownloadBytes = modelBytes + 180;

  Future<SpeechInit> init({void Function(String message)? onNotice}) async {
    if (_worker != null) return SpeechInit.ready;
    if (_initializing) return SpeechInit.unavailable;
    _initializing = true;
    _onNotice = onNotice;
    try {
      final dir = await _modelDirectory();
      final model = File(p.join(dir.path, 'model.int8.onnx'));
      final tokens = File(p.join(dir.path, 'tokens.txt'));
      if (!await _verified(model, modelSha256, modelBytes) ||
          !await _verified(tokens, tokensSha256, 180)) {
        onNotice?.call('جارٍ تنزيل نموذج التسميع القرآني (نحو 35 MiB)…');
        hlog('ASR', 'بدء تنزيل النموذج المثبت $modelRevision');
        await _downloadVerified(
            'model.int8.onnx', model, modelSha256, modelBytes);
        await _downloadVerified('tokens.txt', tokens, tokensSha256, 180);
      }
      _worker = await _AsrWorker.start(
        modelPath: model.path,
        tokensPath: tokens.path,
        sampleRate: _sampleRate,
      );
      _vowelsReady = await _phonemes.init(onNotice: onNotice);
      onNotice?.call('نموذج التسميع المحلي جاهز. يعمل دون اتصال.');
      hlog('ASR',
          'تحميل النموذج محليًا مكتمل؛ CPU; 16 kHz; CTC non-streaming داخل isolate');
      return SpeechInit.ready;
    } on Object catch (e) {
      hlog('ASR', 'تعذّر تجهيز النموذج المحلي: $e');
      onNotice?.call(
          'تعذّر تجهيز نموذج التسميع المحلي. تحقق من الاتصال لتنزيله أول مرة ومساحة التخزين.');
      return SpeechInit.unavailable;
    } finally {
      _initializing = false;
    }
  }

  Future<Directory> _modelDirectory() async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory(p.join(root.path, 'quran_asr', modelRevision));
    await dir.create(recursive: true);
    return dir;
  }

  Future<bool> _verified(File file, String hash, int bytes) async {
    if (!await file.exists() || await file.length() != bytes) return false;
    final actual = await sha256.bind(file.openRead()).first;
    return actual.toString() == hash;
  }

  Future<void> _downloadVerified(
    String name,
    File destination,
    String expectedHash,
    int expectedBytes,
  ) async {
    final temp = File('${destination.path}.download');
    if (await temp.exists()) await temp.delete();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    try {
      final request = await client.getUrl(Uri.parse('$_baseUrl/$name'));
      request.followRedirects = true;
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode} downloading $name');
      }
      final sink = temp.openWrite();
      var received = 0;
      try {
        await for (final chunk in response) {
          received += chunk.length;
          if (received > expectedBytes) {
            throw const FormatException('Model is larger than expected');
          }
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (!await _verified(temp, expectedHash, expectedBytes)) {
        throw const FormatException('SHA-256 or model size check failed');
      }
      if (await destination.exists()) await destination.delete();
      await temp.rename(destination.path);
      hlog('ASR', '$name نُزّل وتحقق SHA-256 ($received bytes)');
    } finally {
      client.close(force: true);
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<void> start({
    required void Function(String transcript) onTranscript,
    required void Function(String message) onFatal,
    void Function(String message)? onNotice,
  }) async {
    _generation++;
    _onTranscript = onTranscript;
    _onFatal = onFatal;
    _onNotice = onNotice;
    _transcriptWords.clear();
    _utterance.clear();
    _preRoll.clear();
    _quietFrames = 0;
    _inSpeech = false;
    _pendingLowByte = null;
    _frame.clear();
    _lastVoiceActivityNotice = DateTime.fromMillisecondsSinceEpoch(0);
    _resultCount = 0;
    if (_worker == null) {
      final result = await init(onNotice: onNotice);
      if (result != SpeechInit.ready) {
        _onFatal?.call('تعذّر تشغيل محرك التسميع المحلي.');
        return;
      }
    }
    if (!await _recorder.hasPermission()) {
      _onFatal?.call(
          'لم يُمنح إذن الميكروفون. فعّله من إعدادات التطبيق ثم أعد المحاولة.');
      return;
    }
    try {
      await _phonemes.start();
      final stream = await _recorder.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _sampleRate,
        numChannels: 1,
        echoCancel: true,
        noiseSuppress: true,
        streamBufferSize: 6400,
      ));
      _recording = true;
      _audioSub = stream.listen(_onPcm,
          onError: (Object e) {
            hlog('ASR', 'خطأ في إدخال الصوت: $e');
            _onFatal?.call('تعذّر التقاط الصوت من الميكروفون.');
          },
          onDone: () => hlog('ASR', 'انتهى تدفق الصوت'));
      hlog('ASR', 'بدأ التسجيل المحلي PCM16 mono 16kHz');
    } on Object catch (e) {
      _recording = false;
      hlog('ASR', 'فشل بدء التسجيل المحلي: $e');
      _onFatal?.call('تعذّر بدء تسجيل الصوت محليًا.');
    }
  }

  void _onPcm(Uint8List bytes) {
    _phonemes.feed(bytes);
    var offset = 0;
    if (_pendingLowByte != null && bytes.isNotEmpty) {
      final sample = (_pendingLowByte! | (bytes[0] << 8));
      _acceptSample((sample > 32767 ? sample - 65536 : sample) / 32768.0);
      _pendingLowByte = null;
      offset = 1;
    }
    for (var i = offset; i + 1 < bytes.length; i += 2) {
      var sample = bytes[i] | (bytes[i + 1] << 8);
      if (sample > 32767) sample -= 65536;
      _acceptSample(sample / 32768.0);
    }
    if ((bytes.length - offset).isOdd) _pendingLowByte = bytes.last;
  }

  void _acceptSample(double sample) {
    _frame.add(sample);
    if (_frame.length < _frameSamples) return;
    var energy = 0.0;
    for (final value in _frame) {
      energy += value * value;
    }
    final rms = math.sqrt(energy / _frame.length);
    onSoundLevel?.call((rms * 12).clamp(0, 1).toDouble());
    final voice = rms >= 0.012;
    if (voice) {
      final now = DateTime.now();
      if (now.difference(_lastVoiceActivityNotice).inMilliseconds >= 300) {
        _lastVoiceActivityNotice = now;
        onVoiceActivity?.call();
      }
    }
    if (voice && !_inSpeech) {
      _inSpeech = true;
      _utterance.addAll(_preRoll);
      _preRoll.clear();
      _quietFrames = 0;
    }
    if (_inSpeech) {
      _utterance.addAll(_frame);
      if (voice) {
        _quietFrames = 0;
      } else {
        _quietFrames++;
      }
      if (_quietFrames >= _silenceFrames) {
        _sealUtterance();
      } else if (_utterance.length >= _maxUtteranceSamples) {
        _sealUtterance(forceSplit: true);
      }
    } else {
      _preRoll.addAll(_frame);
      if (_preRoll.length > _preRollSamples) {
        _preRoll.removeRange(0, _preRoll.length - _preRollSamples);
      }
    }
    _frame.clear();
  }

  final List<double> _frame = [];

  void _sealUtterance({bool forceSplit = false}) {
    final samples = List<double>.of(_utterance);
    _utterance.clear();
    _quietFrames = 0;
    _inSpeech = false;
    // Streaming phonemes already provide the live evidence. The word
    // decoder is reserved for devices where that engine is unavailable.
    if (_vowelsReady) {
      _mergeNextOverlap = false;
      return;
    }
    if (samples.length < _sampleRate ~/ 3) return;
    final mergeOverlap = _mergeNextOverlap;
    _mergeNextOverlap = forceSplit;
    if (forceSplit) {
      _preRoll
        ..clear()
        ..addAll(samples.skip(samples.length > _boundaryOverlapSamples
            ? samples.length - _boundaryOverlapSamples
            : 0));
    }
    _pendingDecodes++;
    final generation = _generation;
    _decodeQueue = _decodeQueue.then((_) async {
      try {
        await _decode(samples,
            mergeOverlap: mergeOverlap, generation: generation);
      } finally {
        _pendingDecodes--;
        if (_pendingDecodes == 0 && !_disposed) onRecognitionIdle?.call();
      }
    });
  }

  Future<void> _decode(List<double> samples,
      {required bool mergeOverlap, required int generation}) async {
    final worker = _worker;
    if (worker == null ||
        _disposed ||
        samples.isEmpty ||
        generation != _generation) {
      return;
    }
    try {
      final decodeTimer = Stopwatch()..start();
      final text = (await worker.recognize(Float32List.fromList(samples),
              sampleRate: _sampleRate))
          .trim();
      decodeTimer.stop();
      if (_disposed || generation != _generation) return;
      _resultCount++;
      hlog(
        'RESULT',
        '#$_resultCount "$text" (local CTC; ${decodeTimer.elapsedMilliseconds}ms; audio=${(samples.length / _sampleRate).toStringAsFixed(1)}s; no confidence emitted)',
      );
      if (text.isNotEmpty) {
        final words =
            text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
        var overlap = 0;
        if (mergeOverlap) {
          final maxOverlap = words.length < _transcriptWords.length
              ? words.length
              : _transcriptWords.length;
          for (var size = maxOverlap < 8 ? maxOverlap : 8; size > 0; size--) {
            var matches = true;
            for (var i = 0; i < size; i++) {
              if (_transcriptWords[_transcriptWords.length - size + i] !=
                  words[i]) {
                matches = false;
                break;
              }
            }
            if (matches) {
              overlap = size;
              break;
            }
          }
        }
        _transcriptWords.addAll(words.skip(overlap));
        if (words.length > overlap) _onTranscript?.call(transcript);
      }
    } on Object catch (e) {
      hlog('ASR', 'فشل فك مقطع صوتي: $e');
      _onNotice?.call(
          'تعذّر تحليل مقطع صوتي محليًا؛ تابع القراءة وسأحتفظ بالمقاطع السابقة.');
    }
  }

  Future<String> stop({bool discardPending = false}) async {
    _recording = false;
    await _audioSub?.cancel();
    _audioSub = null;
    await _phonemes.stop(flush: !discardPending);
    try {
      await _recorder.stop();
    } on Object catch (e) {
      hlog('ASR', 'إيقاف التسجيل: $e');
    }
    if (discardPending) {
      // A phoneme correction already has its evidence. Do not wait for the
      // slower word decoder or let its old result enter the next recording.
      _generation++;
      _utterance.clear();
      _inSpeech = false;
    } else {
      if (_inSpeech && _utterance.isNotEmpty) _sealUtterance();
      await _decodeQueue;
    }
    return transcript;
  }

  Future<void> dispose() async {
    _disposed = true;
    await _audioSub?.cancel();
    _audioSub = null;
    try {
      await _recorder.dispose();
    } on Object catch (_) {}
    await _decodeQueue;
    await _phonemes.dispose();
    await _worker?.close();
    _worker = null;
  }
}

/// Keeps the synchronous CTC decode off Flutter's UI isolate. sherpa-onnx
/// keeps its recognizer in the worker isolate; only PCM and recognized text
/// cross the isolate boundary.
class _AsrWorker {
  _AsrWorker();

  final ReceivePort _messages = ReceivePort();
  final ReceivePort _errors = ReceivePort();
  final ReceivePort _exits = ReceivePort();
  final Completer<SendPort> _ready = Completer<SendPort>();
  final Completer<void> _closedSignal = Completer<void>();
  final Map<int, Completer<String>> _pending = {};
  Isolate? _isolate;
  SendPort? _commands;
  int _nextId = 0;
  bool _closing = false;
  Object? _failure;

  static Future<_AsrWorker> start({
    required String modelPath,
    required String tokensPath,
    required int sampleRate,
  }) async {
    final worker = _AsrWorker();
    worker._messages.listen(worker._onMessage);
    worker._errors.listen((dynamic error) {
      worker._fail(StateError('ASR isolate error: $error'));
    });
    worker._exits.listen((_) {
      if (!worker._closing) {
        worker._fail(StateError('ASR isolate exited unexpectedly'));
      }
    });
    try {
      worker._isolate = await Isolate.spawn<Map<String, Object?>>(
        _asrWorkerMain,
        <String, Object?>{
          'replyPort': worker._messages.sendPort,
          'modelPath': modelPath,
          'tokensPath': tokensPath,
          'sampleRate': sampleRate,
        },
        onError: worker._errors.sendPort,
        onExit: worker._exits.sendPort,
      );
      await worker._ready.future.timeout(const Duration(seconds: 45));
      return worker;
    } on Object {
      await worker.close();
      rethrow;
    }
  }

  Future<String> recognize(Float32List samples,
      {required int sampleRate}) async {
    final commandPort = await _ready.future;
    if (_closing) throw StateError('ASR isolate is closing');
    final failure = _failure;
    if (failure != null) throw failure;
    final id = ++_nextId;
    final result = Completer<String>();
    _pending[id] = result;
    commandPort.send(<String, Object?>{
      'type': 'recognize',
      'id': id,
      'samples': TransferableTypedData.fromList(
          <TypedData>[samples.buffer.asUint8List()]),
      'sampleRate': sampleRate,
    });
    return result.future;
  }

  void _onMessage(Object? message) {
    if (message is! Map) return;
    final type = message['type'];
    if (type == 'ready') {
      _commands = message['commandPort'] as SendPort;
      if (!_ready.isCompleted) _ready.complete(_commands!);
      return;
    }
    if (type == 'initError') {
      _fail(
          StateError('ASR worker initialization failed: ${message['error']}'));
      return;
    }
    if (type == 'closed') {
      if (!_closedSignal.isCompleted) _closedSignal.complete();
      return;
    }
    final id = message['id'];
    if (id is! int) return;
    final completer = _pending.remove(id);
    if (completer == null || completer.isCompleted) return;
    if (type == 'result') {
      completer.complete(message['text'] as String? ?? '');
    } else {
      completer
          .completeError(StateError('ASR decode failed: ${message['error']}'));
    }
  }

  void _fail(Object error) {
    _failure ??= error;
    if (!_ready.isCompleted) _ready.completeError(error);
    for (final completer in _pending.values) {
      if (!completer.isCompleted) completer.completeError(error);
    }
    _pending.clear();
  }

  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    final isolate = _isolate;
    final commandPort = _commands;
    if (isolate != null && commandPort != null) {
      commandPort.send(<String, Object?>{'type': 'close'});
      try {
        await _closedSignal.future.timeout(const Duration(seconds: 3));
      } on TimeoutException {
        // A stuck native call must not keep the app's worker alive forever.
      }
    }
    isolate?.kill(priority: Isolate.immediate);
    _messages.close();
    _errors.close();
    _exits.close();
  }
}

@pragma('vm:entry-point')
void _asrWorkerMain(Map<String, Object?> bootstrap) {
  _runAsrWorker(bootstrap);
}

Future<void> _runAsrWorker(Map<String, Object?> bootstrap) async {
  final replyPort = bootstrap['replyPort'] as SendPort;
  final commands = ReceivePort();
  sherpa.OfflineRecognizer? recognizer;
  try {
    await sherpa.initBindingsAsync();
    recognizer = sherpa.OfflineRecognizer(
      sherpa.OfflineRecognizerConfig(
        model: sherpa.OfflineModelConfig(
          zipformerCtc: sherpa.OfflineZipformerCtcModelConfig(
            model: bootstrap['modelPath'] as String,
          ),
          tokens: bootstrap['tokensPath'] as String,
          numThreads: 2,
          debug: false,
          provider: 'cpu',
        ),
        feat: sherpa.FeatureConfig(sampleRate: bootstrap['sampleRate'] as int),
      ),
    );
    replyPort.send(<String, Object?>{
      'type': 'ready',
      'commandPort': commands.sendPort,
    });

    await for (final message in commands) {
      if (message is! Map) continue;
      if (message['type'] == 'close') {
        recognizer?.free();
        recognizer = null;
        replyPort.send(<String, Object?>{'type': 'closed'});
        commands.close();
        return;
      }
      if (message['type'] != 'recognize') continue;
      final id = message['id'] as int;
      final activeRecognizer = recognizer;
      if (activeRecognizer == null) {
        replyPort.send(<String, Object?>{
          'type': 'recognitionError',
          'id': id,
          'error': 'Recognizer is not initialized',
        });
        continue;
      }
      sherpa.OfflineStream? stream;
      try {
        final bytes =
            (message['samples'] as TransferableTypedData).materialize();
        final samples = bytes.asFloat32List();
        stream = activeRecognizer.createStream();
        stream.acceptWaveform(
          samples: samples,
          sampleRate: message['sampleRate'] as int,
        );
        activeRecognizer.decode(stream);
        final text = activeRecognizer.getResult(stream).text;
        replyPort.send(<String, Object?>{
          'type': 'result',
          'id': id,
          'text': text,
        });
      } on Object catch (error) {
        replyPort.send(<String, Object?>{
          'type': 'recognitionError',
          'id': id,
          'error': '$error',
        });
      } finally {
        stream?.free();
      }
    }
  } on Object catch (error) {
    replyPort.send(<String, Object?>{
      'type': 'initError',
      'error': '$error',
    });
  } finally {
    recognizer?.free();
    commands.close();
  }
}
