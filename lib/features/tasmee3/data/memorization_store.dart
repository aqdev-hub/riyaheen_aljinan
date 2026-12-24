import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/memorization_logic.dart';

/// حفظ مستوى ثبات كل آية (محليًا في SharedPreferences، بلا إنترنت)
class MemorizationStore {
  static const _key = 'tasmee_memory_v1';

  Future<Map<String, AyahMemory>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final result = <String, AyahMemory>{};
      decoded.forEach((k, v) {
        final m = AyahMemory.fromJson(v);
        if (k is String && m != null) result[k] = m;
      });
      return result;
    } on FormatException {
      return {}; // قيمة تالفة: نبدأ من جديد بدل الانهيار
    }
  }

  Future<void> save(Map<String, AyahMemory> memories) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode({for (final e in memories.entries) e.key: e.value.toJson()}));
  }
}
