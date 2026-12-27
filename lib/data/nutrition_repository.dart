import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Protein and water of one day.
class NutritionDay {
  const NutritionDay({this.proteinG = 0, this.waterMl = 0});

  final int proteinG;
  final int waterMl;
}

/// `users/{uid}/nutrition/{YYYY-MM-DD}` (spec 5.2): running totals, changed
/// with increments so taps made offline on two devices add up.
class NutritionRepository {
  NutritionRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _day(String uid, String date) =>
      _db.collection('users').doc(uid).collection('nutrition').doc(date);

  Stream<NutritionDay> watchDay(String uid, String date) =>
      _day(uid, date).snapshots().map(
        (d) => NutritionDay(
          proteinG: ((d.data()?['proteinG'] as num?) ?? 0).round(),
          waterMl: ((d.data()?['waterMl'] as num?) ?? 0).round(),
        ),
      );

  /// Adds to today's totals (negative to undo). Fire-and-forget.
  void add(String uid, String date, {int proteinG = 0, int waterMl = 0}) {
    unawaited(
      _day(uid, date).set({
        'date': date,
        'proteinG': FieldValue.increment(proteinG),
        'waterMl': FieldValue.increment(waterMl),
      }, SetOptions(merge: true)),
    );
  }
}
