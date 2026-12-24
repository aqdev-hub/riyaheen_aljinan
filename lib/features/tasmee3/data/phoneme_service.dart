import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'halaqa_log.dart';

/// Local streaming phoneme recognition. Audio is sent only to the Android
/// interpreter in this process.
class PhonemeSpeech {
  static const _channel = MethodChannel('riyaheen/phonemes');
  static const _revision = '72a26d0765c70f8359b83972d034fbd11022acc8';
  static const _base =
      'https://huggingface.co/obadx/muaalem-fastconformer-base-v1/resolve/$_revision';
  static const _processorName = 'fastconformer_streaming_processor_f32.tflite';
  static const _modelName = 'fastconformer_streaming_int8.tflite';
  static const _files = <(String, int, String)>[
    (
      _processorName,
      1187284,
      '22a1974947a1d46fb38a7d4193aa4765801f711504802456de7ae0a0544ccf2b'
    ),
    (
      _modelName,
      120192384,
      '882353de75defb2fd9c28f671497da848ebd8bc0f124aa1639a09f489bca9677'
    ),
  ];

  bool get supported => Platform.isAndroid;
  bool _ready = false;
  bool _opened = false;
  bool _active = false;
  final _pending = BytesBuilder(copy: false);
  Future<void> _queue = Future<void>.value();
  void Function(List<int>, List<double>)? onTokens;
  void Function()? onUnavailable;

  Future<bool> init({void Function(String)? onNotice}) async {
    if (!supported) return false;
    if (_ready) return true;
    try {
      final root = await getApplicationSupportDirectory();
      final dir = Directory(p.join(root.path, 'muaalem', _revision));
      await dir.create(recursive: true);
      final external = await getExternalStorageDirectory();
      final paths = <String, String>{};
      for (final (name, size, hash) in _files) {
        final file = File(p.join(dir.path, name));
        if (!await _valid(file, size, hash)) {
          final local =
              external == null ? null : File(p.join(external.path, name));
          if (local != null && await _valid(local, size, hash)) {
            onNotice?.call('جارٍ تجهيز ملفات المعلّم المحلية…');
            await local.copy(file.path);
          } else {
            onNotice?.call('جارٍ تنزيل محرك فحص الحركات المحلي (نحو 116 MiB)…');
            await _download(name, file, size, hash);
          }
        }
        paths[name] = file.path;
      }
      await _channel.invokeMethod<bool>('open', <String, String>{
        'modelPath': paths[_modelName]!,
        'processorPath': paths[_processorName]!,
      });
      _opened = true;
      _ready = true;
      hlog('PHONEMES', 'محرك الحروف والحركات المحلي جاهز');
      return true;
    } on Object catch (e) {
      hlog('PHONEMES', 'تعذّر تجهيز محرك الحركات: $e');
      onNotice?.call('تعذّر تشغيل فحص الحركات المحلي. سيُفحص نص الكلمات فقط.');
      return false;
    }
  }

  Future<bool> _valid(File file, int size, String hash) async =>
      await file.exists() &&
      await file.length() == size &&
      (await sha256.bind(file.openRead()).first).toString() == hash;

  Future<void> _download(String name, File file, int size, String hash) async {
    final temp = File('${file.path}.download');
    Object? failure;
    for (var attempt = 0; attempt < 5; attempt++) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 30);
      try {
        var offset = await temp.exists() ? await temp.length() : 0;
        if (offset >= size) {
          if (await _valid(temp, size, hash)) {
            if (await file.exists()) await file.delete();
            await temp.rename(file.path);
            return;
          }
          await temp.delete();
          offset = 0;
        }
        final request = await client.getUrl(Uri.parse('$_base/$name'));
        if (offset > 0) {
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
        }
        final response = await request.close();
        if (response.statusCode == HttpStatus.ok) {
          offset = 0;
        } else if (response.statusCode != HttpStatus.partialContent ||
            !(response.headers.value(HttpHeaders.contentRangeHeader) ?? '')
                .startsWith('bytes $offset-')) {
          throw HttpException('HTTP ${response.statusCode}');
        }
        final sink = temp.openWrite(
            mode: offset == 0 ? FileMode.write : FileMode.append);
        var received = offset;
        try {
          await for (final chunk
              in response.timeout(const Duration(seconds: 60))) {
            received += chunk.length;
            if (received > size) throw const FormatException('Unexpected size');
            sink.add(chunk);
          }
        } finally {
          await sink.close();
        }
        if (!await _valid(temp, size, hash)) {
          throw const FormatException('Unexpected model contents');
        }
        if (await file.exists()) await file.delete();
        await temp.rename(file.path);
        return;
      } on Object catch (e) {
        failure = e;
        if (await temp.exists() && await temp.length() >= size) {
          await temp.delete();
        }
        await Future<void>.delayed(Duration(seconds: attempt + 1));
      } finally {
        client.close(force: true);
      }
    }
    throw FileSystemException('تعذّر تنزيل المحرك: $failure', file.path);
  }

  Future<void> start() async {
    if (!_ready) return;
    try {
      await _queue;
      await _channel.invokeMethod<bool>('reset');
      _pending.clear();
      _active = true;
    } on Object catch (e) {
      _fail(e);
    }
  }

  void _fail(Object error) {
    hlog('PHONEMES', 'تعذّر تحليل الحركات: $error');
    _active = false;
    _ready = false;
    _pending.clear();
    onUnavailable?.call();
  }

  void feed(Uint8List bytes) {
    if (!_active) return;
    _pending.add(bytes);
    if (_pending.length < 16640 || _pending.length.isOdd) return;
    final chunk = _pending.takeBytes();
    _queue = _queue.then((_) async {
      try {
        final result =
            await _channel.invokeMapMethod<String, dynamic>('feed', chunk);
        if (result == null || !_active) return;
        final ids = (result['ids'] as List).cast<int>();
        final margins = (result['margins'] as List).cast<double>();
        if (ids.isNotEmpty) onTokens?.call(ids, margins);
      } on Object catch (e) {
        if (_active) _fail(e);
      }
    });
  }

  Future<void> stop({bool flush = false}) async {
    if (flush && _active) {
      // The streaming encoder needs right context to emit the final sounds.
      // Pad only after microphone capture has stopped.
      feed(Uint8List(32000));
      await _queue;
    }
    _active = false;
    _pending.clear();
    await _queue;
  }

  Future<void> dispose() async {
    await stop();
    if (_opened) {
      await _channel.invokeMethod<bool>('close');
      _opened = false;
      _ready = false;
    }
  }
}
