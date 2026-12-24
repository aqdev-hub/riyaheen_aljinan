import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/memorization_store.dart';
import '../domain/memorization_logic.dart';
import '../domain/recitation_matcher.dart';
import '../domain/tasmee_grading.dart';

// ============================================================
// إعدادات التسميع (محفوظة)
// ============================================================
class TasmeeSettings {
  /// معرّف قارئ الصوت (انظر reciter.dart): الحصري مرتل افتراضيًا
  final String sheikhId;
  final Strictness strictness;

  /// عدد المرات الناجحة المطلوبة لتثبيت الآية في التلقين (آخرها من الحفظ)
  final int talqeenRepeats;

  /// ثواني الصمت قبل أن يلقّنك المعلّم في التسميع
  final int hesitationSeconds;
  final bool offlineOnly;

  /// يقاطعك المعلّم عند خطأ مؤكَّد في التسميع فيتلو الآية وتعيدها من أولها
  final bool interruptOnMistake;

  const TasmeeSettings({
    this.sheikhId = 'husary',
    this.strictness = Strictness.normal,
    this.talqeenRepeats = 3,
    this.hesitationSeconds = 6,
    this.offlineOnly = false,
    this.interruptOnMistake = true,
  });

  TasmeeSettings copyWith({
    String? sheikhId,
    Strictness? strictness,
    int? talqeenRepeats,
    int? hesitationSeconds,
    bool? offlineOnly,
    bool? interruptOnMistake,
  }) {
    return TasmeeSettings(
      sheikhId: sheikhId ?? this.sheikhId,
      strictness: strictness ?? this.strictness,
      talqeenRepeats: talqeenRepeats ?? this.talqeenRepeats,
      hesitationSeconds: hesitationSeconds ?? this.hesitationSeconds,
      offlineOnly: offlineOnly ?? this.offlineOnly,
      interruptOnMistake: interruptOnMistake ?? this.interruptOnMistake,
    );
  }
}

class TasmeeSettingsNotifier extends Notifier<TasmeeSettings> {
  static const _kSheikh = 'tasmee_sheikh';
  static const _kStrict = 'tasmee_strictness';
  static const _kRepeats = 'tasmee_talqeen_repeats';
  static const _kHesitate = 'tasmee_hesitation';
  static const _kOffline = 'tasmee_offline_only';
  static const _kInterrupt = 'tasmee_interrupt_on_mistake';

  @override
  TasmeeSettings build() {
    Future.microtask(_load);
    return const TasmeeSettings();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getInt(_kStrict) ?? Strictness.normal.index;
    state = TasmeeSettings(
      sheikhId: prefs.getString(_kSheikh) ?? 'husary',
      strictness: Strictness.values[s.clamp(0, Strictness.values.length - 1)],
      talqeenRepeats: (prefs.getInt(_kRepeats) ?? 3).clamp(1, 10),
      hesitationSeconds: (prefs.getInt(_kHesitate) ?? 6).clamp(3, 20),
      offlineOnly: prefs.getBool(_kOffline) ?? false,
      interruptOnMistake: prefs.getBool(_kInterrupt) ?? true,
    );
  }

  void update(TasmeeSettings Function(TasmeeSettings) change) {
    state = change(state);
    _save();
  }

  Future<void> _save() async {
    final s = state;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSheikh, s.sheikhId);
    await prefs.setInt(_kStrict, s.strictness.index);
    await prefs.setInt(_kRepeats, s.talqeenRepeats);
    await prefs.setInt(_kHesitate, s.hesitationSeconds);
    await prefs.setBool(_kOffline, s.offlineOnly);
    await prefs.setBool(_kInterrupt, s.interruptOnMistake);
  }
}

final tasmeeSettingsProvider = NotifierProvider<TasmeeSettingsNotifier, TasmeeSettings>(TasmeeSettingsNotifier.new);

// ============================================================
// تقدّم الحفظ (مستوى ثبات كل آية)
// ============================================================
class MemorizationNotifier extends Notifier<Map<String, AyahMemory>> {
  final MemorizationStore _store = MemorizationStore();

  @override
  Map<String, AyahMemory> build() {
    Future.microtask(() async => state = await _store.load());
    return const {};
  }

  /// يسجّل نتيجة جلسة. [talqeen] = جلسة تلقين وربط: كل آية جُرّبت تُعدّ محفوظة
  /// حديثًا (مستوى 1 على الأقل) حتى لو لم يكتمل الربط بدرجة عالية.
  Future<void> record(List<AyahScore> scores, {required bool talqeen, DateTime? now}) async {
    final when = now ?? DateTime.now();
    final updated = {...state};
    for (final s in scores) {
      final key = memoryKey(s.surah, s.ayah);
      final old = updated[key];
      var level = nextLevel(old?.level ?? 0, s.percent);
      if (talqeen && level < kLevelAfterTalqeen) level = kLevelAfterTalqeen;
      updated[key] = AyahMemory(
        level: level,
        lastPercent: s.percent,
        lastReviewed: when,
        attempts: (old?.attempts ?? 0) + 1,
      );
    }
    state = updated;
    await _store.save(updated);
  }
}

final memorizationProvider = NotifierProvider<MemorizationNotifier, Map<String, AyahMemory>>(MemorizationNotifier.new);

/// مستوى صوت الميكروفون (0..1) للعرض أثناء التسميع (يتحدّث بأقل من 8 مرات في الثانية)
final micLevelProvider = StateProvider<double>((ref) => 0.0);
