import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/halaqa_log.dart';
import '../providers/tasmee_providers.dart';

/// يغلّف عنوان الشاشة: الضغط المطوّل ينسخ سجل كل عمليات التسميع (الميكروفون،
/// نتائج التعرف، المؤقتات، صوت الشيخ، الأخطاء) إلى الحافظة لإرساله وتحليله.
class LogCopyTitle extends ConsumerWidget {
  final Widget child;
  const LogCopyTitle({super.key, required this.child});

  Future<void> _copy(BuildContext context, WidgetRef ref) async {
    final s = ref.read(tasmeeSettingsProvider);
    final log = HalaqaLog.instance;
    final header = [
      'رياحين الجنان - سجل حلقة التسميع',
      'وقت النسخ: ${DateTime.now().toIso8601String()}',
      'النظام: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      'الإعدادات: sheikh=${s.sheikhId} strictness=${s.strictness.name} repeats=${s.talqeenRepeats} '
          'hesitation=${s.hesitationSeconds}s offlineOnly=${s.offlineOnly} interrupt=${s.interruptOnMistake}',
      'عدد الأسطر: ${log.length}',
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: log.dump(header: header)));
    HapticFeedback.mediumImpact();
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('تم نسخ سجل التسميع (${log.length} سطر)', style: const TextStyle(fontFamily: 'Scheherazade')),
          duration: const Duration(seconds: 2),
        ));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => _copy(context, ref),
      child: child,
    );
  }
}
