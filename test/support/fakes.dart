import 'package:gymtracker/data/session_repository.dart';
import 'package:gymtracker/domain/session.dart';

/// Records writes instead of sending them to Firestore.
class FakeSessionRepository implements SessionRepository {
  FakeSessionRepository({this.history = const {}, this.todayCardio = const {}});

  /// Cardio codes already logged today, returned by [watchCardioCodes].
  final Set<String> todayCardio;
  final resets = <String>[];

  /// Previous sets per exercise code, returned by [lastSessionSets].
  final Map<String, List<LoggedSet>> history;

  final logged = <String, List<SetEntry>>{};
  final started = <String>[];
  final finished = <String>[];
  final cardio = <String, int>{};
  final deleted = <String>[];
  final skipped = <String>{};
  final swaps = <String, String>{};
  final days = <String>[];

  @override
  Future<List<LoggedSet>> lastSessionSets(
    String uid,
    String exerciseCode, {
    required String excludeSessionId,
  }) async => history[exerciseCode] ?? const [];

  @override
  void logExercise(
    String uid, {
    required String sessionId,
    required String date,
    required String exerciseCode,
    required List<SetEntry> sets,
    required DateTime now,
  }) => logged[exerciseCode] = sets;

  @override
  void startSession(
    String uid, {
    required String sessionId,
    required String date,
    required String dayId,
    required String title,
    required String? dayType,
    required DateTime now,
  }) {
    started.add(sessionId);
    days.add(dayId);
  }

  @override
  void changeDay(
    String uid, {
    required String sessionId,
    required String dayId,
    required String title,
    required String? dayType,
  }) => days.add(dayId);

  @override
  void setSkipped(
    String uid,
    String sessionId,
    Iterable<String> codes, {
    required bool skipped,
  }) => skipped ? this.skipped.addAll(codes) : this.skipped.removeAll(codes);

  @override
  void setSwap(String uid, String sessionId, String from, String? to) =>
      to == null ? swaps.remove(from) : swaps[from] = to;

  @override
  void deleteExercise(
    String uid, {
    required String sessionId,
    required String exerciseCode,
    required Iterable<int> setNumbers,
  }) {
    deleted.add(exerciseCode);
    logged.remove(exerciseCode);
  }

  @override
  Stream<Set<String>> watchCardioCodes(String uid, String sessionId) =>
      Stream.value(todayCardio);

  @override
  void resetSession(
    String uid, {
    required String sessionId,
    required Iterable<LoggedSet> sets,
    required Iterable<String> cardioCodes,
  }) => resets.add(sessionId);

  @override
  void finishSession(String uid, String sessionId, DateTime now) =>
      finished.add(sessionId);

  @override
  void logCardio(
    String uid, {
    required String sessionId,
    required String date,
    required String exerciseCode,
    required int minutes,
    double? incline,
    double? speedKmh,
  }) => cardio[exerciseCode] = minutes;

  @override
  Stream<List<SessionInfo>> watchRecentSessions(String uid, {int limit = 14}) =>
      Stream.value(const []);

  @override
  Stream<List<LoggedSet>> watchSetsSince(String uid, String date) =>
      Stream.value(const []);
}
