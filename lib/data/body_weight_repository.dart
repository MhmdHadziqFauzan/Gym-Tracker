import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/body_weight.dart';

/// `users/{uid}/body_weight/{YYYY-MM-DD}` (spec 5.2). The date is the ID,
/// so saving a day again overwrites it. Writes are fire-and-forget (2.2).
///
/// The date is also stored as a field: ordering by the document ID
/// descending would need a composite index, a plain field does not.
class BodyWeightRepository {
  BodyWeightRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _entries(String uid) =>
      _db.collection('users').doc(uid).collection('body_weight');

  /// Newest first.
  Stream<List<BodyWeightEntry>> watch(String uid, {int limit = 180}) =>
      _entries(uid)
          .orderBy('date', descending: true)
          .limit(limit)
          .snapshots()
          .map(
            (q) => [
              for (final d in q.docs)
                BodyWeightEntry(
                  date: d.id,
                  weightKg: (d.data()['weightKg'] as num).toDouble(),
                ),
            ],
          );

  void save(String uid, String date, double weightKg) {
    unawaited(
      _entries(uid)
          .doc(date)
          .set({'date': date, 'weightKg': BodyWeightEntry.round(weightKg)}),
    );
  }

  void delete(String uid, String date) {
    unawaited(_entries(uid).doc(date).delete());
  }
}
