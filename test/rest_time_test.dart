/// Rest and over-rest are added to the session, and the report splits the
/// workout time.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/app/providers.dart';
import 'package:gymtracker/data/rest_alerts.dart';
import 'package:gymtracker/domain/session.dart';
import 'package:gymtracker/features/session/rest_timer.dart';

import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final start = DateTime(2026, 12, 30, 18);
  late DateTime now;
  late FakeSessionRepository repo;
  late ProviderContainer container;

  SessionInfo session({
    DateTime? finishedAt,
    int paused = 0,
    int? rest = 0,
    int over = 0,
    RunningRest? running,
  }) => SessionInfo(
    id: '2026-12-30',
    date: '2026-12-30',
    dayId: 'wed',
    title: 'Pull A',
    startedAt: start,
    finishedAt: finishedAt,
    pausedSeconds: paused,
    restSeconds: rest,
    overRestSeconds: over,
    runningRest: running,
  );

  Future<RestTimer> timer([RunningRest? running]) async {
    now = start;
    repo = FakeSessionRepository();
    container = ProviderContainer(
      overrides: [
        uidProvider.overrideWithValue('u1'),
        clockProvider.overrideWithValue(() => now),
        sessionRepositoryProvider.overrideWithValue(repo),
        restAlertsProvider.overrideWithValue(const NoRestAlerts()),
        recentSessionsProvider.overrideWith(
          (ref) => Stream.value([session(running: running)]),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(restTimerProvider, (_, _) {});
    await container.read(recentSessionsProvider.future);
    await container.pump();
    return container.read(restTimerProvider.notifier);
  }

  void pass(int seconds) => now = now.add(Duration(seconds: seconds));

  test('a rest that is cut short counts as long as it took', () async {
    final rest = await timer();
    rest.start(90, next: 'set 2');
    expect(repo.runningRest!.endsAt, start.add(const Duration(seconds: 90)));
    pass(40);
    rest.stop();
    rest.stop();
    expect(repo.rests, [(40, 0)]);
    expect(repo.runningRest, isNull);
  });

  test('time after the end is over-rest, 15 minutes at most', () async {
    final rest = await timer();
    rest.start(90, next: 'set 2');
    pass(110);
    rest.stop();
    rest.start(60, next: 'set 3');
    pass(7200);
    rest.stop();
    expect(repo.rests, [(90, 20), (60, 900)]);
  });

  test('+30 s makes it longer; the next set ends it', () async {
    final rest = await timer();
    rest.start(60, next: 'set 2');
    pass(50);
    rest.addSeconds(30);
    pass(35);
    rest.start(60, next: 'set 3');
    expect(repo.rests, [(85, 0)]);
    pass(70);
    // Over already: the over-rest counts, and a new rest starts.
    rest.addSeconds(30);
    pass(10);
    rest.stop();
    expect(repo.rests, [(85, 0), (60, 10), (10, 0)]);
  });

  test('a rest from before a restart goes on', () async {
    final rest = await timer(
      RunningRest(
        startedAt: start.subtract(const Duration(seconds: 100)),
        endsAt: start.subtract(const Duration(seconds: 10)),
        next: 'set 2',
      ),
    );
    expect(container.read(restTimerProvider)!.next, 'set 2');
    rest.stop();
    expect(repo.rests, [(90, 10)]);
  });

  test('a deleted session gets nothing', () async {
    final rest = await timer();
    rest.start(90, next: 'set 2');
    rest.discard();
    expect(repo.rests, isEmpty);
  });

  test('the report: net time, training against cardio', () {
    final end = start.add(const Duration(minutes: 125));
    final time = TimeSplit.of(
      session(finishedAt: end, paused: 600, rest: 1200, over: 300),
      cardioMinutes: 30,
    )!;
    expect(time.net, const Duration(minutes: 90));
    expect(time.training, const Duration(hours: 1));
    expect(time.ratio, '2 : 1');

    TimeSplit split(int minutes, int cardio) => TimeSplit.of(
      session(
        finishedAt: start.add(Duration(minutes: minutes)),
        rest: null,
      ),
      cardioMinutes: cardio,
    )!;
    expect(split(50, 30).ratio, '1 : 1.5');
    expect(split(50, 0).ratio, isNull);
    expect(split(20, 45).training, Duration.zero);
    expect(split(50, 0).rest, isNull);
    expect(TimeSplit.of(session(), cardioMinutes: 0), isNull);
  });

  test('a running rest survives the session document', () {
    final rest = RunningRest(
      startedAt: start,
      endsAt: start.add(const Duration(seconds: 90)),
      next: 'set 2',
    );
    final read = SessionInfo.fromJson('x', {
      'date': '2026-12-30',
      'rest': rest.toJson(),
    });
    expect(read.runningRest!.endsAt, rest.endsAt);
    expect(read.restSeconds, isNull);
  });
}
