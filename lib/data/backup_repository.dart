import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../src/rust/api/backup.dart' as core;
import '../src/rust/api/model.dart' as core;

/// Everything of a user as one JSON file (spec 5.4). The Rust core checks and
/// upgrades a file before anything is written.
class BackupRepository {
  BackupRepository(this._db);

  final FirebaseFirestore _db;

  /// JSON key → collection, and the field that holds the document ID.
  static const _collections = {
    'programDays': ('program_days', 'dayId'),
    'sessions': ('sessions', 'id'),
    'sets': ('sets', 'id'),
    'cardio': ('cardio', 'id'),
    'bodyWeight': ('body_weight', 'date'),
    'nutrition': ('nutrition', 'date'),
  };
  static const _timeFields = {'startedAt', 'finishedAt', 'performedAt'};

  Future<String> export(String uid, DateTime now) async {
    final user = _db.collection('users').doc(uid);
    final profile = await user.get();
    final parts = await Future.wait([
      for (final (name, _) in _collections.values) user.collection(name).get(),
    ]);
    final json = {
      'format': 'gym-tracker-backup',
      'schemaVersion': 1,
      'exportedAt': now.toUtc().toIso8601String(),
      'settings': encode(
        Map<String, dynamic>.from((profile.data()?['settings'] as Map?) ?? {}),
      ),
      for (final (i, e) in _collections.entries.indexed)
        e.key: [
          for (final d in parts[i].docs)
            {...encode(d.data()), e.value.$2: d.id},
        ],
    };
    final text = const JsonEncoder.withIndent(' ').convert(json);
    // Never hand out a file the import would refuse.
    await core.validateBackup(json: text);
    return text;
  }

  /// What a file contains, upgraded to the current format. Throws
  /// [core.BackupError] when it is not a usable backup.
  Future<(core.BackupSummary, String)> check(String text) async {
    final upgraded = await core.migrateBackup(json: text);
    return (await core.validateBackup(json: upgraded), upgraded);
  }

  /// Writes a checked backup. Entries with the same ID are replaced, others
  /// stay. Writes are queued, so this also works offline.
  void import(String uid, String checked) {
    final json = jsonDecode(checked) as Map<String, dynamic>;
    final user = _db.collection('users').doc(uid);
    final writes =
        <(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>[
          for (final e in _collections.entries)
            for (final item in (json[e.key] as List?) ?? const [])
              if (documentOf(item as Map<String, dynamic>, e.value.$2)
                  case (final id, final data)?)
                (user.collection(e.value.$1).doc(id), data),
        ];
    final settings = json['settings'] as Map<String, dynamic>;
    if (settings.isNotEmpty) {
      unawaited(user.set({'settings': settings}, SetOptions(merge: true)));
    }
    // Firestore takes at most 500 writes per batch.
    for (var i = 0; i < writes.length; i += 400) {
      final batch = _db.batch();
      for (final (ref, data) in writes.skip(i).take(400)) {
        batch.set(ref, data);
      }
      unawaited(batch.commit());
    }
  }

  /// Timestamps become ISO text.
  @visibleForTesting
  static Map<String, dynamic> encode(Map<String, dynamic> data) => {
    for (final e in data.entries)
      e.key: switch (e.value) {
        final Timestamp t => t.toDate().toUtc().toIso8601String(),
        final v => v,
      },
  };

  /// Document ID and body of one entry, `null` without a usable ID.
  @visibleForTesting
  static (String, Map<String, dynamic>)? documentOf(
    Map<String, dynamic> item,
    String idField,
  ) {
    final id = item[idField];
    if (id is! String || id.isEmpty || id.contains('/')) return null;
    return (
      id,
      {
        for (final e in item.entries)
          // `date` is both the ID and a field; the other IDs are not stored.
          if (e.key != idField || idField == 'date')
            e.key: _timeFields.contains(e.key) && e.value is String
                ? switch (DateTime.tryParse(e.value as String)) {
                    final t? => Timestamp.fromDate(t),
                    null => null,
                  }
                : e.value,
      },
    );
  }
}
