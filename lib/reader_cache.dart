import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';
import 'models.dart';

/// Salinan nasehat terbit di perangkat pembaca.
class ReaderCache {
  ReaderCache(this._prefs) {
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      for (final e in json['topics'] as List) {
        final t = Topic.fromJson(e);
        topics[t.id] = t;
      }
      for (final e in json['items'] as List) {
        final n = Nasehat.fromJson(e);
        items[n.id] = n;
      }
      cursor = DateTime.tryParse(json['cursor'] as String? ?? '');
    } catch (error) {
      // Salinan rusak: buang, lalu unduh ulang semuanya.
      debugPrint('Salinan lokal diabaikan: $error');
      topics.clear();
      items.clear();
    }
  }

  static const _key = 'nasehatku.salinan';

  final SharedPreferences _prefs;
  final topics = <String, Topic>{};
  final items = <String, Nasehat>{};
  DateTime? cursor;

  bool get isEmpty => items.isEmpty;

  Future<void> apply(ChangeBatch batch) async {
    for (final change in batch.changes) {
      final data = change.data;
      if (change.kind == Change.topic) {
        data == null
            ? topics.remove(change.id)
            : topics[change.id] = Topic.fromJson(data);
      } else {
        data == null
            ? items.remove(change.id)
            : items[change.id] = Nasehat.fromJson(data);
      }
    }
    cursor = batch.cursor ?? cursor;
    await _prefs.setString(
      _key,
      jsonEncode({
        'topics': [for (final t in topics.values) t.toJson()],
        'items': [for (final n in items.values) n.toJson()],
        'cursor': cursor?.toIso8601String(),
      }),
    );
  }
}
