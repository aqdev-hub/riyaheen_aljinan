import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/quran_design/quran_design.dart' show OrnateButton, OrnateDialogFrame;
import '../../core/ui/ornate_components.dart';
import '../../core/ui/ornate_frame.dart';
import '../../core/ui/quran_ui_tokens.dart';
import '../../data/audio/audio_file_store.dart';
import '../../domain/entities/reciter.dart';
import '../riverpod/quran_providers.dart';

/// إدارة ملفات التلاوة المحمّلة على الجهاز: قائمة (قارئ، سورة) بعدد الآيات
/// المحمّلة وحجمها، مع حذف سورة أو حذف الكل. الحالة الفارغة: «لا توجد ملفات
/// محمّلة بعد». الإطار بفانوسين وزهور وقباب كما في التصميم المرجعي.
class DownloadsManagerPage extends ConsumerStatefulWidget {
  const DownloadsManagerPage({super.key});

  @override
  ConsumerState<DownloadsManagerPage> createState() => _DownloadsManagerPageState();
}

class _DownloadsManagerPageState extends ConsumerState<DownloadsManagerPage> {
  List<AudioFolderStat>? _stats;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final stats = await AudioFileStore.instance.scan();
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _failed = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  Future<bool> _confirm(String title, String message) async {
    final result = await OrnateDialogFrame.show<bool>(
      context,
      title: title,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(message, textAlign: TextAlign.center, textDirection: TextDirection.rtl, style: QuranUiText.body),
      ),
      actions: [
        OrnateButton(label: 'إلغاء', color: const Color(0xFFB71C1C), onTap: () => Navigator.of(context).pop(false)),
        OrnateButton(label: 'حذف', color: QuranUiColors.purple, onTap: () => Navigator.of(context).pop(true)),
      ],
    );
    return result ?? false;
  }

  Future<void> _deleteOne(AudioFolderStat s, String surahName) async {
    final ok = await _confirm('حذف الملفات', 'حذف ملفات سورة $surahName بصوت ${reciterNameForFolder(s.folder)}؟');
    if (!ok) return;
    try {
      await AudioFileStore.instance.deleteSurah(s.folder, s.surah);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر حذف الملفات', style: TextStyle(fontFamily: QuranUiText.fontUi))));
      }
    }
    await _reload();
  }

  Future<void> _deleteAll() async {
    final ok = await _confirm('حذف الكل', 'حذف كل ملفات التلاوة المحمّلة؟ ستحتاج إلى الإنترنت لتشغيلها مجددًا.');
    if (!ok) return;
    try {
      await AudioFileStore.instance.deleteAll();
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر حذف الملفات', style: TextStyle(fontFamily: QuranUiText.fontUi))));
      }
    }
    await _reload();
  }

  String _size(int bytes) {
    final mb = bytes / (1024 * 1024);
    return mb < 0.1 ? 'أقل من 0.1 م.ب' : '${mb.toStringAsFixed(1)} م.ب';
  }

  @override
  Widget build(BuildContext context) {
    final surahs = ref.watch(surahListProvider).value ?? const [];
    final names = {for (final s in surahs) s.number: s.name};
    final counts = {for (final s in surahs) s.number: s.ayahCount};
    final stats = _stats;

    Widget body;
    if (_failed) {
      body = Center(child: Text('تعذّر قراءة الملفات المحمّلة', style: QuranUiText.body.copyWith(color: QuranUiColors.mutedInk)));
    } else if (stats == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (stats.isEmpty) {
      body = Align(
        alignment: const Alignment(0, -0.85),
        child: Text('لا توجد ملفات محملة بعد', style: QuranUiText.body.copyWith(fontSize: 20, color: QuranUiColors.mutedInk)),
      );
    } else {
      body = ListView.builder(
        padding: const EdgeInsets.only(top: 6, bottom: 12),
        itemCount: stats.length,
        itemBuilder: (context, i) {
          final s = stats[i];
          final name = names[s.surah] ?? '${s.surah}';
          final total = counts[s.surah];
          final countText = total == null ? '${s.files} آية' : '${s.files} من $total آية';
          return Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
            decoration: BoxDecoration(
              color: QuranUiColors.cardFill,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: QuranUiColors.cardBorder, width: 1.4),
            ),
            child: Row(
              textDirection: TextDirection.rtl,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('سورة $name', style: QuranUiText.title.copyWith(fontSize: 20)),
                      Text(reciterNameForFolder(s.folder), style: QuranUiText.label.copyWith(fontSize: 14, color: QuranUiColors.purple)),
                      Text('$countText • ${_size(s.bytes)}', style: QuranUiText.label.copyWith(fontSize: 13, color: QuranUiColors.mutedInk)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'حذف',
                  icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFB71C1C)),
                  onPressed: () => _deleteOne(s, name),
                ),
              ],
            ),
          );
        },
      );
    }

    return Scaffold(
      backgroundColor: QuranUiColors.purpleDeep,
      body: OrnatePageBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
            child: OrnateFrame(
              expand: true,
              twinLanterns: true,
              silhouette: true,
              topGem: true,
              bottomGem: true,
              floralWidth: 64,
              contentPadding: const EdgeInsets.fromLTRB(28, 22, 28, 40),
              child: Column(
                children: [
                  Text('إدارة الملفات المحملة', textAlign: TextAlign.center, style: QuranUiText.title.copyWith(fontSize: 24)),
                  const SizedBox(height: 14),
                  Expanded(child: body),
                  const SizedBox(height: 8),
                  Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      Expanded(child: OrnateTab(label: 'رجوع', selected: true, onTap: () => Navigator.of(context).maybePop())),
                      if (stats != null && stats.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Expanded(child: OrnateTab(label: 'حذف الكل', selected: false, onTap: _deleteAll)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
