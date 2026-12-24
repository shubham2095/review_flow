import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, on this phone, what was already done with each AI image
/// (posted, added to photos, scheduled), like the web does, so the image page
/// can say so and nobody posts the same picture twice by accident.
class AiPublishLog {
  static const _key = 'eydia_aistudio_done';

  /// The actions that can be remembered.
  static const post = 'post';
  static const photo = 'photo';
  static const schedule = 'schedule';

  static Future<Map<String, List<String>>> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final e in decoded.entries)
          e.key.toString(): [
            if (e.value is List)
              for (final a in e.value as List) a.toString(),
          ],
      };
    } catch (_) {
      return {};
    }
  }

  /// What was done with [imageId] so far.
  static Future<Set<String>> doneFor(String imageId) async =>
      (await read())[imageId]?.toSet() ?? <String>{};

  static Future<void> mark(String imageId, String action) async {
    if (action != post && action != photo && action != schedule) return;
    try {
      final all = await read();
      final cur = {...?all[imageId], action};
      all[imageId] = cur.toList();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(all));
    } catch (_) {
      // Not remembered: the page just will not show the tick.
    }
  }
}
