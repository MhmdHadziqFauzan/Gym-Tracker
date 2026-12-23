import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/program.dart';
import '../domain/session.dart';

/// A program day read from Firestore, with its sync state (spec 2.2).
class ProgramDaySnapshot {
  const ProgramDaySnapshot({required this.day, required this.hasPendingWrites});

  /// `null` while the program has not been seeded yet.
  final ProgramDay? day;

  /// `true` = "Tersimpan di HP" (not yet on the server), `false` = "Tersinkron".
  final bool hasPendingWrites;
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
    if (snapshot.data()?['seedVersion'] != null) return;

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

  /// Fire-and-forget (spec 2.2).
  void saveDisplayName(String uid, String displayName) {
    unawaited(
      _userDoc(uid).set({'displayName': displayName}, SetOptions(merge: true)),
    );
  }

  Stream<ProgramDaySnapshot> watchProgramDay(String uid, String dayId) =>
      _userDoc(uid)
          .collection('program_days')
          .doc(dayId)
          .snapshots(includeMetadataChanges: true)
          .map((doc) {
            final data = doc.data();
            return ProgramDaySnapshot(
              day: data == null
                  ? null
                  : ProgramDay.fromJson({...data, 'dayId': doc.id}),
              hasPendingWrites: doc.metadata.hasPendingWrites,
            );
          });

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
