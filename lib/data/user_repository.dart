import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../domain/program.dart';
import '../domain/session.dart';

/// Every program day of the user, with its sync state.
class ProgramSnapshot {
  const ProgramSnapshot({required this.days, required this.hasPendingWrites});

  /// Empty while the program has not been seeded yet.
  final List<ProgramDay> days;
  final bool hasPendingWrites;

  ProgramDay? byId(String id) => days.where((d) => d.dayId == id).firstOrNull;

  /// Days offered in the day picker, in program order (Mon..Sun).
  List<ProgramDay> ofKind(DayKind kind) =>
      days.where((d) => d.kind == kind).toList();

  /// The program day for [kind] and [variant] ("A"/"B"), falling back to
  /// the first day of that kind.
  ProgramDay? pick(DayKind kind, String variant) {
    final options = ofKind(kind);
    return options.where((d) => d.variant == variant).firstOrNull ??
        options.firstOrNull;
  }
}

/// User data under `users/{uid}` (spec 5.2).
class UserRepository {
  UserRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  /// Writes the default program and settings on first sign-in (when the user
  /// document has no `seedVersion`). The write is fire-and-forget so the UI
  /// never waits for the server (spec 2.2).
  Future<void> ensureSeeded(User user, ProgramSeed seed, DateTime today) async {
    final userDoc = _userDoc(user.uid);
    final DocumentSnapshot<Map<String, dynamic>> snapshot;
    try {
      snapshot = await userDoc.get();
    } on FirebaseException {
      // Offline with an empty cache: try again on the next start.
      return;
    }
    final seeded = (snapshot.data()?['seedVersion'] as num?)?.toInt();
    if (seeded != null) {
      final changes = seedMigration(snapshot.data()!, seeded, seed);
      if (changes.isEmpty) return;
      final batch = _db.batch()..update(userDoc, changes);
      for (final MapEntry(key: dayId, value: added) in programAdditions(
        seeded,
        seed,
      ).entries) {
        batch.update(userDoc.collection('program_days').doc(dayId), {
          'exercises': FieldValue.arrayUnion(added),
        });
      }
      unawaited(batch.commit());
      return;
    }

    final batch = _db.batch()
      ..set(userDoc, {
        // Left out when unknown so it never overwrites a name set later.
        if (user.displayName != null) 'displayName': user.displayName,
        'createdAt': FieldValue.serverTimestamp(),
        'seedVersion': seed.seedVersion,
        'settings': {
          ...seed.defaultSettings,
          'cycleStartDate': formatDate(today),
        },
      }, SetOptions(merge: true));
    for (final day in seed.days) {
      batch.set(
        userDoc.collection('program_days').doc(day.dayId),
        day.toFirestore(),
      );
    }
    unawaited(batch.commit());
  }

  /// Field updates that bring a user seeded with [from] up to [seed]. Values
  /// the user changed are kept; only untouched defaults are replaced.
  @visibleForTesting
  static Map<String, Object?> seedMigration(
    Map<String, dynamic> user,
    int from,
    ProgramSeed seed,
  ) {
    if (from >= seed.seedVersion) return const {};
    final settings = (user['settings'] as Map?) ?? const {};
    final changes = <String, Object?>{'seedVersion': seed.seedVersion};
    // v2 (2026-12-24): dumbbell rack 2,5-30 kg.
    if (from < 2) {
      final current = [
        for (final w in (settings['dumbbellWeightsKg'] as List?) ?? const [])
          (w as num).toDouble(),
      ];
      if (current.isEmpty || listEquals(current, _dumbbellsV1)) {
        changes['settings.dumbbellWeightsKg'] =
            seed.defaultSettings['dumbbellWeightsKg'];
      }
    }
    return changes;
  }

  /// Exercises a newer seed added to a program day, per day id, for a user
  /// seeded with [from]. They are appended to the day (arrayUnion).
  @visibleForTesting
  static Map<String, List<Map<String, dynamic>>> programAdditions(
    int from,
    ProgramSeed seed,
  ) {
    final added = <String, List<Map<String, dynamic>>>{};
    // v3 (2026-12-24): Seated Leg Curl in Full Body (owner).
    if (from < 3) {
      for (final day in seed.days) {
        for (final e in day.exercises) {
          if (_addedInV3.contains(e.exerciseCode)) {
            (added[day.dayId] ??= []).add(e.toJson());
          }
        }
      }
    }
    return added;
  }

  static const _addedInV3 = {'070'};

  static const _dumbbellsV1 = [
    2.0, 4.0, 6.0, 8.0, 10.0, 12.5, 15.0, 17.5, 20.0, 22.5, 25.0, //
  ];

  /// Fire-and-forget (spec 2.2).
  void saveDisplayName(String uid, String displayName) {
    unawaited(
      _userDoc(uid).set({'displayName': displayName}, SetOptions(merge: true)),
    );
  }

  Stream<ProgramSnapshot> watchProgram(String uid) =>
      _userDoc(uid)
          .collection('program_days')
          .snapshots(includeMetadataChanges: true)
          .map(
            (q) => ProgramSnapshot(
              days: [
                for (final d in q.docs)
                  ProgramDay.fromJson({...d.data(), 'dayId': d.id}),
              ]..sort((a, b) => a.weekday.compareTo(b.weekday)),
              hasPendingWrites: q.metadata.hasPendingWrites,
            ),
          );

  /// `null` = follow the program's rest per exercise. Fire-and-forget.
  void saveRestSeconds(String uid, int? seconds) {
    unawaited(_userDoc(uid).update({'settings.restSeconds': seconds}));
  }

  Stream<UserSettings> watchSettings(String uid) => _userDoc(uid)
      .snapshots()
      .map(
        (doc) => UserSettings.fromJson(
          doc.data()?['settings'] as Map<String, dynamic>?,
        ),
      );

  /// `YYYY-MM-DD` in the device time zone.
  static String formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
