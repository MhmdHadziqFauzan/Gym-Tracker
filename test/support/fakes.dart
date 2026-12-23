import 'package:gymtracker/data/session_repository.dart';
import 'package:gymtracker/domain/session.dart';

/// Records writes instead of sending them to Firestore.
class FakeSessionRepository implements SessionRepository {
  FakeSessionRepository({this.history = const {}});

  /// Previous sets per exercise code, returned by [lastSessionSets].
  final Map<String, List<LoggedSet>> history;

  final logged = <String, List<SetEntry>>{};
  final started = <String>[];
  final finished = <String>[];
  final cardio = <String, int>{};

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
    required DateTime now,
  }) => started.add(sessionId);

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
