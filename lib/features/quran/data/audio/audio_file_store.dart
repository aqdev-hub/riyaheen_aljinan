import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import '../../domain/audio/audio_logic.dart';
import '../../domain/entities/reciter.dart';
import '../../domain/entities/tafsir.dart' show AyahRef;

/// إحصاء ملفات سورة محمّلة لقارئ (لصفحة إدارة الملفات)
class AudioFolderStat {
  final String folder;
  final int surah;
  final int files;
  final int bytes;
  const AudioFolderStat(this.folder, this.surah, this.files, this.bytes);
}

class AudioDownloadResult {
  final int total;
  final int downloaded;
  final int alreadyHad;
  final int failed;
  final bool cancelled;
  const AudioDownloadResult({
    required this.total,
    required this.downloaded,
    required this.alreadyHad,
    required this.failed,
    required this.cancelled,
  });
}

/// مخزن ملفات التلاوة على الجهاز + تنزيلها من everyayah.com.
///
/// المسار: <مجلد قواعد البيانات>/quran_audio/<مجلد القارئ>/<SSSAAA>.mp3
/// نستخدم getDatabasesPath() من sqflite (مضافة أصلًا) كي لا نضيف تبعية جديدة؛
/// هو مجلد خاص بالتطبيق يُحذف بحذفه. الكتابة عبر ملف مؤقت .part ثم إعادة
/// تسمية، فلا يبقى ملف نصف محمّل يُعدّ سليمًا.
class AudioFileStore {
  AudioFileStore._();
  static final AudioFileStore instance = AudioFileStore._();

  static final RegExp _fileName = RegExp(r'^(\d{3})(\d{3})\.mp3$');

  Directory? _root;

  Future<Directory> _rootDir() async {
    final cached = _root;
    if (cached != null) return cached;
    final dbPath = await getDatabasesPath();
    final dir = Directory(p.join(dbPath, 'quran_audio'));
    await dir.create(recursive: true);
    _root = dir;
    return dir;
  }

  Future<File> _fileFor(String folder, int surah, int ayah) async {
    final root = await _rootDir();
    return File(p.join(root.path, folder, audioFileName(surah, ayah)));
  }

  /// الملف المحلي إن وُجد وكان غير فارغ، وإلا null
  Future<File?> existing(Reciter reciter, int surah, int ayah) async {
    final f = await _fileFor(reciter.folder, surah, ayah);
    if (await f.exists() && await f.length() > 0) return f;
    return null;
  }

  Future<void> _downloadOne(HttpClient client, Reciter reciter, int surah, int ayah) async {
    final target = await _fileFor(reciter.folder, surah, ayah);
    await target.parent.create(recursive: true);
    final part = File('${target.path}.part');
    try {
      final uri = Uri.parse(ayahAudioUrl(reciter.folder, surah, ayah));
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 20));
      final response = await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException('HTTP ${response.statusCode}', uri: uri);
      }
      final sink = part.openWrite();
      await response.pipe(sink);
      if (await part.length() == 0) {
        throw const FileSystemException('ملف فارغ');
      }
      await part.rename(target.path);
    } on Object {
      if (await part.exists()) {
        await part.delete();
      }
      rethrow;
    }
  }

  /// يحمّل [refs] بثلاثة مسارات متوازية، ويتخطى الموجود، ويدعم الإلغاء.
  /// لا يرمي عند فشل آية: يعدّ الإخفاقات ويكمل الباقي.
  Future<AudioDownloadResult> downloadMany(
    Reciter reciter,
    List<AyahRef> refs, {
    required void Function(int done, int total) onProgress,
    required bool Function() cancelled,
  }) async {
    final pending = <AyahRef>[];
    for (final r in refs) {
      if (await existing(reciter, r.surah, r.ayah) == null) pending.add(r);
    }
    final alreadyHad = refs.length - pending.length;
    var done = alreadyHad;
    var downloaded = 0;
    var failed = 0;
    var index = 0;
    onProgress(done, refs.length);

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    Future<void> worker() async {
      while (!cancelled()) {
        if (index >= pending.length) return;
        final ref = pending[index++];
        try {
          await _downloadOne(client, reciter, ref.surah, ref.ayah);
          downloaded++;
          done++;
          onProgress(done, refs.length);
        } on Exception {
          failed++;
        }
      }
    }

    try {
      await Future.wait([worker(), worker(), worker()]);
    } finally {
      client.close(force: true);
    }
    return AudioDownloadResult(
      total: refs.length,
      downloaded: downloaded,
      alreadyHad: alreadyHad,
      failed: failed,
      cancelled: cancelled(),
    );
  }

  /// يمسح المجلد ويجمع عدد ملفات وحجم كل (قارئ، سورة)
  Future<List<AudioFolderStat>> scan() async {
    final root = await _rootDir();
    final counts = <String, (int, int)>{}; // "folder|surah" -> (files, bytes)
    await for (final entity in root.list()) {
      if (entity is! Directory) continue;
      final folder = p.basename(entity.path);
      await for (final file in entity.list()) {
        if (file is! File) continue;
        final match = _fileName.firstMatch(p.basename(file.path));
        if (match == null) continue;
        final surah = int.parse(match.group(1)!);
        final key = '$folder|$surah';
        final prev = counts[key] ?? (0, 0);
        counts[key] = (prev.$1 + 1, prev.$2 + await file.length());
      }
    }
    final stats = <AudioFolderStat>[];
    counts.forEach((key, v) {
      final parts = key.split('|');
      stats.add(AudioFolderStat(parts[0], int.parse(parts[1]), v.$1, v.$2));
    });
    stats.sort((a, b) {
      final c = a.folder.compareTo(b.folder);
      return c != 0 ? c : a.surah.compareTo(b.surah);
    });
    return stats;
  }

  Future<void> deleteSurah(String folder, int surah) async {
    final root = await _rootDir();
    final dir = Directory(p.join(root.path, folder));
    if (!await dir.exists()) return;
    final prefix = surah.toString().padLeft(3, '0');
    await for (final file in dir.list()) {
      if (file is File && p.basename(file.path).startsWith(prefix)) {
        await file.delete();
      }
    }
  }

  Future<void> deleteAll() async {
    final root = await _rootDir();
    await for (final entity in root.list()) {
      await entity.delete(recursive: true);
    }
  }
}
