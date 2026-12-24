import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/app/providers.dart';
import 'package:gymtracker/data/rest_alerts.dart';
import 'package:gymtracker/data/seed_repository.dart';
import 'package:gymtracker/data/user_repository.dart';
import 'package:gymtracker/domain/catalog.dart';
import 'package:gymtracker/domain/program.dart';
import 'package:gymtracker/domain/session.dart';
import 'package:gymtracker/features/session/rest_timer.dart';
import 'package:gymtracker/features/session/session_logic.dart';

/// Records what the rest timer asks the notification layer to do.
class _Alerts implements RestAlerts {
  final calls = <String>[];

  @override
  Future<void> start({required DateTime endsAt, required String next}) async =>
      calls.add('start ${endsAt.toIso8601String()} $next');

  @override
  Future<void> cancel() async => calls.add('cancel');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  late ProgramSeed seed;

  setUpAll(() async {
    final repo = SeedRepository(rootBundle);
    catalog = await repo.loadCatalog();
    seed = await repo.loadProgram();
  });

  ProgramDay day(String id) => seed.days.firstWhere((d) => d.dayId == id);

  group('day types (owner, 2026-12-24)', () {
    test('program days map to Full Body / Push / Pull with variants', () {
      final kinds = {for (final d in seed.days) d.dayId: (d.kind, d.variant)};
      expect(kinds['mon'], (DayKind.fullBody, ''));
      expect(kinds['tue'], (DayKind.push, 'A'));
      expect(kinds['wed'], (DayKind.pull, 'A'));
      expect(kinds['thu'], (DayKind.push, 'B'));
      expect(kinds['fri'], (DayKind.pull, 'B'));
      // Optional cardio and rest are not offered in the day picker.
      expect(kinds['sat']!.$1, isNull);
      expect(kinds['sun']!.$1, isNull);
    });

    test('program snapshot picks a day by type and variant', () {
      final program = ProgramSnapshot(days: seed.days, hasPendingWrites: false);
      expect(program.pick(DayKind.push, 'B')!.dayId, 'thu');
      expect(program.pick(DayKind.pull, 'A')!.dayId, 'wed');
      expect(program.pick(DayKind.fullBody, '')!.dayId, 'mon');
      // Unknown variant: the first day of that type.
      expect(program.pick(DayKind.push, 'C')!.dayId, 'tue');
    });

    test('old sessions without dayType still get a type from the title', () {
      const s = SessionInfo(
        id: '2026-12-23',
        date: '2026-12-23',
        dayId: 'wed',
        title: 'Pull A',
      );
      expect(s.kind, DayKind.pull);
      expect(s.variant, 'A');
    });
  });

  group('Ganti Variasi', () {
    test('a swap replaces the code and keeps the program target', () {
      final fri = day('fri');
      final plan = effectivePlan(fri, {'003': '002'});
      expect(plan.map((p) => p.code), ['002', '007', '035', '017', '018']);
      expect(plan.first.programCode, '003');
      expect(plan.first.isSwapped, isTrue);
      expect(plan.first.target.sets, 3);
      expect(planItems(plan, catalog).first.exerciseCode, '002');
    });

    test(
      'options are the other lifts on the same machine, not in the plan',
      () {
        final plan = effectivePlan(day('fri'), const {});
        final options = swapOptions(plan.first, plan, catalog);
        expect(options.map((x) => x.code), ['001', '002', '004', '005']);
        // On the cable station the curls of the same day are not offered.
        final cable = swapOptions(plan[1], plan, catalog).map((x) => x.code);
        expect(cable, isNot(contains('017')));
        expect(cable, isNot(contains('018')));
        expect(cable, isNot(contains('007')));
      },
    );
  });

  group('rest time', () {
    test('global setting overrides the program rest', () {
      expect(const UserSettings().restFor(120), 120);
      expect(const UserSettings(restSeconds: 90).restFor(120), 90);
      expect(UserSettings.fromJson({'restSeconds': 180}).restSeconds, 180);
      expect(UserSettings.restChoices, [60, 90, 120, 180]);
    });

    test('timer keeps endsAt, extends and cancels the alert', () {
      var now = DateTime(2026, 12, 25, 18);
      final alerts = _Alerts();
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          restAlertsProvider.overrideWithValue(alerts),
        ],
      );
      addTearDown(container.dispose);
      final timer = container.read(restTimerProvider.notifier);

      timer.start(90, next: 'set 2');
      var state = container.read(restTimerProvider)!;
      expect(state.endsAt, DateTime(2026, 12, 25, 18, 1, 30));
      expect(state.remaining(now), const Duration(seconds: 90));

      now = now.add(const Duration(seconds: 60));
      expect(state.remaining(now), const Duration(seconds: 30));
      timer.addSeconds(30);
      state = container.read(restTimerProvider)!;
      expect(state.endsAt, DateTime(2026, 12, 25, 18, 2));
      expect(state.totalSeconds, 120);

      // Long after the end: never negative.
      expect(state.remaining(now.add(const Duration(hours: 1))), Duration.zero);

      timer.stop();
      expect(container.read(restTimerProvider), isNull);
      expect(alerts.calls, [
        'start 2026-12-25T18:01:30.000 set 2',
        'start 2026-12-25T18:02:00.000 set 2',
        'cancel',
      ]);
    });
  });
}
