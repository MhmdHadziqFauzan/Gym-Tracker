/// Session flow and home with the real Rust core and a fake repository (no
/// Firebase).
@TestOn('vm')
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gymtracker/app/widgets/exercise_motion.dart';
import 'package:gymtracker/app/providers.dart';
import 'package:gymtracker/app/theme.dart';
import 'package:gymtracker/app/widgets/swipe_to_confirm.dart';
import 'package:gymtracker/data/rest_alerts.dart';
import 'package:gymtracker/data/seed_repository.dart';
import 'package:gymtracker/data/user_repository.dart';
import 'package:gymtracker/domain/catalog.dart';
import 'package:gymtracker/domain/program.dart';
import 'package:gymtracker/domain/session.dart';
import 'package:gymtracker/features/session/rest_timer.dart';
import 'package:gymtracker/features/session/session_screen.dart';
import 'package:gymtracker/features/today/today_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/rust_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  late ProgramSeed program;
  late List<ProgramDay> days;
  // Friday 25 Dec. Pull B: 003 lat pulldown, 007 + 017 + 018 cable station,
  // 035 rear delt fly, treadmill 061. Without 071, so the lat pulldown has
  // one exercise; the test for 071 uses the whole program.
  final friday = DateTime(2026, 12, 25, 18);
  const today = '2026-12-25';

  setUpAll(() async {
    await initRustHost();
    final seed = SeedRepository(rootBundle);
    catalog = await seed.loadCatalog();
    program = await seed.loadProgram();
    days = [
      for (final d in program.days)
        d.copyWith(
          exercises: [
            for (final e in d.exercises)
              if (e.exerciseCode != '071') e,
          ],
        ),
    ];
  });

  SessionInfo started(
    String dayId, {
    Set<String> skipped = const {},
    DateTime? startedAt,
    DateTime? pausedAt,
  }) {
    final day = program.days.firstWhere((d) => d.dayId == dayId);
    return SessionInfo(
      id: today,
      date: today,
      dayId: dayId,
      title: day.title,
      dayType: day.kind?.id,
      startedAt: startedAt,
      pausedAt: pausedAt,
      skipped: skipped,
    );
  }

  Future<FakeSessionRepository> pump(
    WidgetTester tester,
    Widget screen, {
    Map<String, List<LoggedSet>> history = const {},
    List<SessionInfo> sessions = const [],
    List<LoggedSet> sets = const [],
    Set<String> todayCardio = const {},
    Size size = const Size(1080, 2400),
    List<ProgramDay>? programDays,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final repo = FakeSessionRepository(
      history: history,
      todayCardio: todayCardio,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith((ref) async => catalog),
          authStateProvider.overrideWith((ref) => Stream.value(null)),
          uidProvider.overrideWithValue('u1'),
          clockProvider.overrideWithValue(() => friday),
          programProvider.overrideWith(
            (ref) => Stream.value(
              ProgramSnapshot(
                days: programDays ?? days,
                hasPendingWrites: false,
              ),
            ),
          ),
          userSettingsProvider.overrideWith(
            (ref) =>
                Stream.value(UserSettings.fromJson(program.defaultSettings)),
          ),
          recentSessionsProvider.overrideWith((ref) => Stream.value(sessions)),
          recentSetsProvider.overrideWith((ref) => Stream.value(sets)),
          sessionRepositoryProvider.overrideWithValue(repo),
          restAlertsProvider.overrideWithValue(const NoRestAlerts()),
        ],
        child: MaterialApp.router(
          theme: buildDarkTheme(),
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (context, state) => screen),
              GoRoute(
                path: '/session',
                builder: (context, state) => const Text('SESSION'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  /// A rest opens full screen by itself; goes back to the sets. Its waves
  /// never settle, so the time is pumped by hand.
  Future<void> minimizeRest(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Skip rest'), findsOneWidget);
    await tester.tap(find.text('Minimize'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Minimize'), findsNothing);
  }

  /// Lets snack bars time out so no timer is left at the end of a test.
  Future<void> settleSnackBars(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  }

  final history003 = {
    '003': [
      for (var n = 1; n <= 3; n++)
        LoggedSet(
          sessionId: '2026-12-18',
          date: '2026-12-18',
          exerciseCode: '003',
          setNumber: n,
          weightKg: 40,
          reps: 10,
        ),
    ],
  };

  group('session', () {
    testWidgets('opens with a start slider of three cards, compounds first', (
      tester,
    ) async {
      await pump(tester, const SessionScreen(), sessions: [started('fri')]);
      expect(find.text('Pull B'), findsOneWidget);
      expect(find.text('Which machine first?'), findsOneWidget);
      expect(
        find.text('Best start: 2 compound exercises while you are fresh'),
        findsOneWidget,
      );
      expect(find.text('START HERE'), findsOneWidget);
      expect(find.text('Start at Lat Pulldown'), findsOneWidget);

      // Third card: the isolation-only machine, just as free to pick.
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('Rear Delt / Pec Fly Machine'), findsOneWidget);
      expect(find.text('ALSO GOOD'), findsWidgets);
      expect(find.text('Start at Rear Delt / Pec Fly Machine'), findsOneWidget);

      await tester.tap(find.text('See all machines'));
      await tester.pumpAndSettle();
      expect(find.text('Pick a machine'), findsOneWidget);
      expect(find.text('To treadmill'), findsOneWidget);
    });

    testWidgets('the workout time is a round button that opens the clock', (
      tester,
    ) async {
      final start = friday.subtract(const Duration(minutes: 12, seconds: 5));
      var repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri', startedAt: start)],
      );
      expect(find.text('12'), findsOneWidget);
      // Next to the title, not above it.
      expect(
        tester.getCenter(find.byTooltip('Workout time')).dy,
        closeTo(tester.getCenter(find.byTooltip('Close')).dy, 12),
      );
      await tester.tap(find.byTooltip('Workout time'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00 : 12 : 05'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause workout'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(repo.pauses, ['pause']);
      expect(find.text('00 : 12 : 05'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [
          started(
            'fri',
            startedAt: start,
            pausedAt: friday.subtract(const Duration(seconds: 90)),
          ),
        ],
      );
      // A page of its own, with the length of this pause.
      expect(find.text('Paused for'), findsOneWidget);
      expect(find.text('1:30'), findsOneWidget);
      expect(find.text('Workout time stopped at 10:35'), findsOneWidget);
      await tester.tap(find.byTooltip('Resume workout'));
      await tester.pumpAndSettle();
      expect(repo.pauses, ['resume 90']);
    });

    testWidgets('any machine can open the session', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
      );
      await tester.tap(find.text('See all machines'));
      await tester.pumpAndSettle();
      expect(find.text('LATER'), findsNothing);
      await tester.tap(find.text('Rear Delt / Pec Fly Machine'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
      await minimizeRest(tester);
      expect(repo.logged.keys, ['035']);
      // The compound is still what the app recommends next.
      expect(find.text('Which machine next?'), findsOneWidget);
      expect(find.text('BEST NEXT'), findsOneWidget);
      await tester.tap(find.byTooltip('Skip rest'));
      await settleSnackBars(tester);
    });

    testWidgets('two weight columns, RIR, swipe, then undo', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
        history: history003,
      );
      await tester.tap(find.text('Start at Lat Pulldown'));
      await tester.pumpAndSettle();

      expect(find.text('Close-Grip Lat Pulldown'), findsOneWidget);
      expect(find.text('3 sets × 10 reps'), findsOneWidget);
      // Every set hit 10 (the top of 3 x 10): Rust suggests the next plate.
      expect(find.text('Go up to 45 kg'), findsOneWidget);
      expect(find.text('SET 1–2'), findsOneWidget);
      expect(find.text('LAST SET'), findsOneWidget);
      expect(findNumber('45'), findsNWidgets(2));
      expect(
        find.text('Last time December 18: 40 kg × 10, 10, 10'),
        findsOneWidget,
      );

      // Heavier last set, RIR 0 (to failure).
      await tester.tap(find.bySemanticsLabel('Increase last set weight'));
      await tester.pump();
      expect(findNumber('50'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('^RIR 0')));
      await tester.pump();

      await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
      await minimizeRest(tester);
      expect(repo.logged['003']!.map((s) => s.weightKg), [45, 45, 50]);
      expect(repo.logged['003']!.map((s) => s.rir), [null, null, 0]);
      // Back on the slider; the rest timer runs before the next equipment.
      expect(find.text('Best next: 1 more compound exercise'), findsOneWidget);
      expect(find.text('Rest 2:00'), findsOneWidget);
      expect(find.text('Close-Grip Lat Pulldown saved (3 sets)'), findsOne);

      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(repo.deleted, ['003']);
      expect(find.text('Rest 2:00'), findsNothing);
      // Back on the lat pulldown to log it again.
      expect(find.text('Slide to save'), findsOneWidget);
      await settleSnackBars(tester);
    });

    testWidgets('ticking a set off starts the rest timer', (tester) async {
      await pump(tester, const SessionScreen(), sessions: [started('fri')]);
      await tester.tap(find.text('Start at Lat Pulldown'));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel(RegExp('^Mark set 1 done')));
      await minimizeRest(tester);
      expect(find.text('Rest 2:00'), findsOneWidget);
      expect(find.text('Next: set 2 Close-Grip Lat Pulldown'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Set 1 done')), findsOneWidget);

      await tester.tap(find.text('+30 s'));
      await tester.pump();
      expect(find.text('Rest 2:30'), findsOneWidget);

      await tester.tap(find.byTooltip('Skip rest'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Rest '), findsNothing);
    });

    testWidgets('skip an exercise, then bring it back', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
      );
      await tester.tap(find.text('Start at Lat Pulldown'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(repo.skipped, {'003'});
      // One compound skipped: the opening shrinks to the other one.
      expect(
        find.text('Best start: 1 compound exercise while you are fresh'),
        findsOneWidget,
      );

      // The last card leads to every machine.
      for (var i = 0; i < 2; i++) {
        await tester.drag(find.byType(PageView), const Offset(-300, 0));
        await tester.pumpAndSettle();
      }
      expect(find.text('Choose another machine'), findsOneWidget);
      await tester.tap(find.text('See all machines'));
      await tester.pumpAndSettle();
      expect(find.text('SKIPPED'), findsOneWidget);
      await tester.tap(find.text('Lat Pulldown'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Do it again'));
      await tester.pumpAndSettle();
      expect(repo.skipped, isEmpty);
      expect(find.text('Close-Grip Lat Pulldown'), findsOneWidget);
      await settleSnackBars(tester);
    });

    testWidgets('jump to the treadmill skips what is left', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
      );
      await tester.tap(find.text('See all machines'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('To treadmill'));
      await tester.pumpAndSettle();
      expect(find.text('Go straight to the treadmill?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'To treadmill'));
      await tester.pumpAndSettle();

      expect(repo.skipped, {'003', '007', '035', '017', '018'});
      expect(find.text('Slide to save treadmill'), findsOneWidget);
    });

    testWidgets('add an exercise from the equipment grid', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
      );
      await tester.tap(find.text('See all machines'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Add exercise'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();
      expect(
        find.text('Only for today\'s session. Your program stays the same.'),
        findsOneWidget,
      );
      // Machines first, then the variations of the one picked.
      expect(find.textContaining('001 · '), findsNothing);
      await tester.tap(find.text('Lat Pulldown').last);
      await tester.pumpAndSettle();
      expect(find.text('Pick a variation'), findsOneWidget);
      expect(find.text('001 · Lat Pulldown'), findsOneWidget);
      // Already in Pull B: not offered again.
      expect(find.text('003 · Close-Grip Lat Pulldown'), findsNothing);
      // System back returns to the machines.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Pick a variation'), findsNothing);

      // Cardio is never offered.
      await tester.enterText(find.byType(TextField).last, 'treadmill');
      await tester.pumpAndSettle();
      expect(find.text('No matching machines.'), findsOneWidget);
      // An exercise name finds its machine.
      await tester.enterText(find.byType(TextField).last, 'preacher curl');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preacher Curl Bench + EZ Bar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('037 · EZ Bar Preacher Curl'));
      await tester.pumpAndSettle();

      // Its Pull A target, not a default.
      expect(repo.extras['037']!.targetLabel, '3 x 10-12');
      expect(
        find.text('EZ Bar Preacher Curl added (3 x 10-12)'),
        findsOneWidget,
      );
      // Its machine opens right away.
      expect(find.text('Preacher Curl Bench + EZ Bar'), findsOneWidget);
      expect(find.text('Slide to save'), findsOneWidget);
      await settleSnackBars(tester);
    });

    testWidgets('after the last exercise: add one more, or take it out', (
      tester,
    ) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [
          started('fri', skipped: {'003', '007', '035', '017', '018'}),
        ],
      );
      expect(find.text('Slide to save treadmill'), findsOneWidget);
      expect(
        find.text('All exercises done. Still got energy?'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '048');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dumbbell Rack + Bench'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('048 · Dumbbell Curl'));
      await tester.pumpAndSettle();

      // Not in any program day: default isolation target.
      expect(repo.extras['048']!.targetLabel, '3 x 10-15');
      expect(find.text('Dumbbell Curl'), findsWidgets);
      expect(find.text('Slide to save treadmill'), findsNothing);

      // "Lewati" on an added exercise takes it out again.
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(repo.extras, isEmpty);
      expect(repo.skipped, isNot(contains('048')));
      expect(find.text('Dumbbell Curl removed from session'), findsOneWidget);
      expect(find.text('Slide to save treadmill'), findsOneWidget);
      await settleSnackBars(tester);
    });

    testWidgets('a treadmill-only day offers no extra exercises', (
      tester,
    ) async {
      await pump(tester, const SessionScreen(), sessions: [started('sat')]);
      expect(find.text('Slide to save treadmill'), findsOneWidget);
      expect(find.text('All exercises done. Still got energy?'), findsNothing);
    });

    testWidgets('swap to another variation on the same machine', (
      tester,
    ) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
      );
      await tester.tap(find.text('Start at Lat Pulldown'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switch variation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('002 · Seated Lat Pulldown'));
      await tester.pumpAndSettle();

      expect(repo.swaps, {'003': '002'});
      expect(find.text('Seated Lat Pulldown'), findsOneWidget);
      expect(find.text('VARIATION'), findsOneWidget);
      // The program target stays.
      expect(find.text('3 sets × 10 reps'), findsOneWidget);

      await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
      await minimizeRest(tester);
      expect(repo.logged.keys, ['002']);
      await tester.tap(find.byTooltip('Skip rest'));
      await settleSnackBars(tester);
    });

    testWidgets('Pull B pairs the pulldown with the Seated Lat Pull', (
      tester,
    ) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
        programDays: program.days,
      );
      await tester.tap(find.text('Start at Lat Pulldown'));
      await tester.pumpAndSettle();
      expect(find.text('2 exercises today · 2 left'), findsOneWidget);
      // The illustration stays, also with two options above it.
      expect(
        tester.getSize(find.byType(ExerciseMotion)).shortestSide,
        greaterThan(90),
      );
      await tester.tap(find.text('Seated Lat Pull'));
      await tester.pumpAndSettle();
      expect(find.text('Seated Lat Pull'), findsNWidgets(2));
      expect(find.text('3 sets × 10–12 reps'), findsOneWidget);

      await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
      await minimizeRest(tester);
      expect(repo.logged.keys, ['071']);
      await tester.tap(find.byTooltip('Skip rest'));
      await settleSnackBars(tester);
    });

    testWidgets('one equipment with several exercises offers a choice', (
      tester,
    ) async {
      await pump(tester, const SessionScreen(), sessions: [started('fri')]);
      await tester.tap(find.text('See all machines'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cable Station'));
      await tester.pumpAndSettle();

      expect(find.text('Pick an exercise'), findsOneWidget);
      expect(find.text('3 exercises today · 3 left'), findsOneWidget);
      // The compound row is chosen first, but the curls are free to pick.
      expect(find.text('One-Arm Cable Row'), findsNWidgets(2));
      expect(find.text('3 sets × 10 reps per side'), findsOneWidget);
      expect(find.text('New exercise: start light'), findsOneWidget);

      await tester.tap(find.text('Cable Curl (Straight Bar)'));
      await tester.pumpAndSettle();
      expect(find.text('One-Arm Cable Row'), findsOneWidget);
      expect(find.text('Cable Curl (Straight Bar)'), findsNWidgets(2));
      await settleSnackBars(tester);
    });

    testWidgets('fits a small phone', (tester) async {
      await pump(
        tester,
        const SessionScreen(),
        sessions: [started('fri')],
        size: const Size(360 * 2.625, 640 * 2.625),
      );
      await tester.tap(find.text('Start at Lat Pulldown'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('LAST SET'), findsOneWidget);
    });

    testWidgets('cardio day goes straight to the treadmill', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('sat')],
      );
      expect(find.text('Slide to save treadmill'), findsOneWidget);
      expect(findNumber('30'), findsOneWidget);

      await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(repo.cardio['061'], 30);
      expect(repo.finished, [today]);
      expect(find.text('Workout complete!'), findsOneWidget);
    });

    testWidgets('the treadmill variation can be changed', (tester) async {
      final repo = await pump(
        tester,
        const SessionScreen(),
        sessions: [started('sat')],
      );
      // 30 min at 3,5 km/h.
      expect(find.textContaining('≈ 1.8 km'), findsOneWidget);
      await tester.tap(find.text('Interval Walk'));
      await tester.pumpAndSettle();
      expect(find.text('063'), findsOneWidget);

      await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(repo.cardio, {'063': 30});
    });
  });

  group('home', () {
    const pullA = SessionInfo(
      id: '2026-12-23',
      date: '2026-12-23',
      dayId: 'wed',
      title: 'Pull A',
    );
    const pullASet = LoggedSet(
      sessionId: '2026-12-23',
      date: '2026-12-23',
      exerciseCode: '031',
      setNumber: 1,
      weightKg: 50,
      reps: 12,
    );

    testWidgets('recommends the next day type and starts the picked one', (
      tester,
    ) async {
      final repo = await pump(
        tester,
        const TodayScreen(),
        sessions: const [pullA],
        sets: const [pullASet],
      );
      // After Pull comes Leg Day (Push → Pull → Leg → Full Body).
      expect(find.text('PICK A WORKOUT'), findsOneWidget);
      expect(find.text('SUGGESTED'), findsOneWidget);
      expect(
        find.text('Last workout was Pull A, so Leg Day is up next.'),
        findsOneWidget,
      );
      expect(find.text('Leg Day'), findsNWidgets(2)); // title + tile
      // 4 light leg exercises + the treadmill; nothing to reset.
      expect(find.text('0/5'), findsOneWidget);
      expect(
        find.text('4 exercises · 10 sets · treadmill 15 min'),
        findsOneWidget,
      );
      expect(find.text('Reset'), findsNothing);
      // Four tiles in rotation order.
      expect(find.text('Push A'), findsOneWidget);
      expect(find.text('Pull B'), findsOneWidget);
      expect(find.text('Full Body'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Pull B')).dx,
        lessThan(tester.getCenter(find.text('Full Body')).dx),
      );

      await tester.tap(find.text('Full Body'));
      await tester.pumpAndSettle();
      // Whole body: 7 exercises + the treadmill.
      expect(find.text('0/8'), findsOneWidget);
      expect(
        find.text('7 exercises · 15 sets · treadmill 20 min'),
        findsOneWidget,
      );

      await tester.tap(find.text('Push A'));
      await tester.pumpAndSettle();
      expect(find.text('Push A'), findsNWidgets(2));
      expect(find.text('Variant'), findsOneWidget);

      await tester.tap(find.text('Start workout'));
      await tester.pumpAndSettle();
      expect(repo.started, [today]);
      expect(repo.days, ['tue']);
      expect(find.text('SESSION'), findsOneWidget);
    });

    testWidgets('lists the last sessions with their day icon', (tester) async {
      await pump(
        tester,
        const TodayScreen(),
        sessions: const [pullA],
        sets: const [pullASet],
      );
      await tester.scrollUntilVisible(
        find.text('Pull A'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Pull A'), findsOneWidget);
      expect(find.text('600'), findsWidgets);
      expect(find.bySemanticsLabel('Pull'), findsWidgets);
    });

    testWidgets('a started session with sets fixes the day type', (
      tester,
    ) async {
      await pump(
        tester,
        const TodayScreen(),
        sessions: [started('thu'), pullA],
        sets: const [
          pullASet,
          LoggedSet(
            sessionId: today,
            date: today,
            exerciseCode: '022',
            setNumber: 1,
            weightKg: 30,
            reps: 12,
          ),
        ],
      );
      expect(find.text('TODAY\'S WORKOUT'), findsOneWidget);
      expect(find.text('SUGGESTED'), findsNothing);
      expect(find.text('Push B'), findsWidgets);
      expect(find.text('1/6'), findsOneWidget);
      expect(find.text('Continue workout'), findsOneWidget);
    });

    testWidgets('skipped exercises are not counted as logged', (tester) async {
      await pump(
        tester,
        const TodayScreen(),
        sessions: [
          started('thu', skipped: const {'030', '044'}),
          pullA,
        ],
        sets: const [
          pullASet,
          LoggedSet(
            sessionId: today,
            date: today,
            exerciseCode: '022',
            setNumber: 1,
            weightKg: 30,
            reps: 12,
          ),
        ],
      );
      expect(find.text('1/6'), findsOneWidget);
      expect(find.textContaining('2 skipped'), findsOneWidget);
    });

    testWidgets('Rest Day marks the day', (tester) async {
      final repo = await pump(
        tester,
        const TodayScreen(),
        sessions: const [pullA],
        sets: const [pullASet],
      );
      await tester.ensureVisible(find.text('Rest Day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rest Day'));
      await tester.pumpAndSettle();
      expect(repo.restDays, [today]);
      expect(repo.started, isEmpty);
    });

    testWidgets('a rest day locks the card until the padlock is tapped', (
      tester,
    ) async {
      final repo = await pump(
        tester,
        const TodayScreen(),
        sessions: const [
          SessionInfo(
            id: today,
            date: today,
            dayId: SessionInfo.restDay,
            title: 'Rest Day',
            dayType: SessionInfo.restDay,
          ),
          pullA,
        ],
        sets: const [pullASet],
      );
      expect(find.bySemanticsLabel('Fri 25, rest day'), findsOneWidget);
      expect(find.textContaining('Tap the lock to train'), findsOneWidget);
      // The locked card does not react.
      await tester.tap(find.text('Start workout'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(repo.started, isEmpty);

      // Asks first; staying in bed is fine too.
      await tester.tap(find.byTooltip('Unlock today'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nah, keep resting'));
      await tester.pumpAndSettle();
      expect(repo.resets, isEmpty);
      await tester.tap(find.byTooltip('Unlock today'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Yes, let's train"));
      await tester.pumpAndSettle();
      expect(repo.resets, [today]);
    });

    testWidgets('a started treadmill-only day is fixed', (tester) async {
      await pump(tester, const TodayScreen(), sessions: [started('sat')]);
      expect(find.text('TODAY\'S WORKOUT'), findsOneWidget);
      expect(find.text('Cardio (optional)'), findsOneWidget);
      expect(find.text('0/1'), findsOneWidget);
      expect(find.text('Rest Day'), findsNothing);
    });

    testWidgets('the treadmill is one step of the day', (tester) async {
      await pump(
        tester,
        const TodayScreen(),
        sessions: [started('thu')],
        sets: const [
          LoggedSet(
            sessionId: today,
            date: today,
            exerciseCode: '022',
            setNumber: 1,
            weightKg: 30,
            reps: 12,
          ),
        ],
        todayCardio: const {'062'},
      );
      expect(find.text('2/6'), findsOneWidget);
    });

    testWidgets('reset asks first, then deletes the day', (tester) async {
      final repo = await pump(
        tester,
        const TodayScreen(),
        sessions: [started('thu'), pullA],
        sets: const [
          pullASet,
          LoggedSet(
            sessionId: today,
            date: today,
            exerciseCode: '022',
            setNumber: 1,
            weightKg: 30,
            reps: 12,
          ),
        ],
      );
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(find.text('Reset today\'s workout?'), findsOneWidget);

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(repo.resets, isEmpty);

      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();
      expect(repo.resets, [today]);
      expect(find.text('Today\'s workout was reset'), findsOneWidget);
      await settleSnackBars(tester);
    });
  });
}
