/// M4 screens: history list and session detail, body weight. Fake
/// repositories, real Rust core for the weight trend.
@TestOn('vm')
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gymtracker/app/providers.dart';
import 'package:gymtracker/app/theme.dart';
import 'package:gymtracker/data/seed_repository.dart';
import 'package:gymtracker/domain/body_weight.dart';
import 'package:gymtracker/domain/catalog.dart';
import 'package:gymtracker/domain/session.dart';
import 'package:gymtracker/features/body_weight/body_weight_screen.dart';
import 'package:gymtracker/features/body_weight/weight_chart.dart';
import 'package:gymtracker/features/history/history_screen.dart';
import 'package:gymtracker/features/history/session_detail_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/rust_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  final thursday = DateTime(2026, 12, 24, 19);

  setUpAll(() async {
    await initRustHost();
    catalog = await SeedRepository(rootBundle).loadCatalog();
  });

  LoggedSet set(
    String session,
    String code,
    int n,
    double kg, {
    int reps = 12,
    int? rir,
  }) => LoggedSet(
    sessionId: session,
    date: session,
    exerciseCode: code,
    setNumber: n,
    weightKg: kg,
    reps: reps,
    rir: rir,
    performedAt: DateTime.parse('${session}T18:00:00')
        .add(Duration(minutes: int.parse(code) + n)),
  );

  final fullBody = SessionInfo(
    id: '2026-12-21',
    date: '2026-12-21',
    dayId: 'mon',
    title: 'Full Body',
    dayType: 'full_body',
    startedAt: DateTime(2026, 12, 21, 18),
    finishedAt: DateTime(2026, 12, 21, 18, 52),
    skipped: const {'021'},
  );
  const pullB = SessionInfo(
    id: '2026-11-27',
    date: '2026-11-27',
    dayId: 'fri',
    title: 'Pull B',
    dayType: 'pull',
  );
  // Opened and reset: nothing logged, not finished.
  const empty = SessionInfo(
    id: '2026-12-22',
    date: '2026-12-22',
    dayId: 'tue',
    title: 'Push A',
  );
  final sets = [
    set('2026-12-21', '064', 1, 40, rir: 2),
    set('2026-12-21', '064', 2, 40, rir: 2),
    set('2026-12-21', '064', 3, 50, reps: 8, rir: 0),
    set('2026-12-21', '022', 1, 30),
    set('2026-12-21', '022', 2, 30),
    set('2026-11-27', '003', 1, 35),
  ];
  const cardio = [
    CardioEntry(
      sessionId: '2026-12-21',
      date: '2026-12-21',
      exerciseCode: '062',
      minutes: 20,
      incline: 3,
      speedKmh: 3.6,
    ),
  ];

  Future<FakeSessionRepository> pump(
    WidgetTester tester,
    String initial, {
    FakeBodyWeightRepository? weights,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final repo = FakeSessionRepository()
      ..sessions = [empty, fullBody, pullB]
      ..sets = sets
      ..cardioEntries = cardio;
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          catalogProvider.overrideWith((ref) async => catalog),
          authStateProvider.overrideWith((ref) => Stream.value(null)),
          uidProvider.overrideWithValue('u1'),
          clockProvider.overrideWithValue(() => thursday),
          sessionRepositoryProvider.overrideWithValue(repo),
          bodyWeightRepositoryProvider.overrideWithValue(
            weights ?? FakeBodyWeightRepository(),
          ),
        ],
        child: MaterialApp.router(
          theme: buildDarkTheme(),
          routerConfig: GoRouter(
            initialLocation: initial,
            routes: [
              GoRoute(
                path: '/history',
                builder: (context, state) => const HistoryScreen(),
              ),
              GoRoute(
                path: '/history/:id',
                builder: (context, state) =>
                    SessionDetailScreen(sessionId: state.pathParameters['id']!),
              ),
              GoRoute(
                path: '/weight',
                builder: (context, state) => const BodyWeightScreen(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  group('history', () {
    testWidgets('lists sessions per month without empty ones', (tester) async {
      await pump(tester, '/history');
      expect(find.text('History'), findsOneWidget);
      expect(find.text('2 sessions · 2,500 kg volume'), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('Full Body'), findsOneWidget);
      expect(find.text('Pull B'), findsOneWidget);
      expect(find.text('Push A'), findsNothing); // nothing logged
      expect(
        find.text('2 exercises · 5 sets · treadmill 20 min · 52 min'),
        findsOneWidget,
      );
      expect(find.text('UNFINISHED'), findsOneWidget); // Pull B
      expect(find.text('Load more'), findsNothing);
    });

    testWidgets('opens a session with its sets and treadmill', (tester) async {
      await pump(tester, '/history');
      await tester.tap(find.text('Full Body'));
      await tester.pumpAndSettle();

      expect(find.text('Workout details'), findsOneWidget);
      expect(
        find.text('Monday, December 21, 2026 · 18:00–18:52'),
        findsOneWidget,
      );
      // 32 minutes on machines, 20 on the treadmill.
      expect(find.text('Training : Cardio'), findsOneWidget);
      expect(find.text('1.6 : 1'), findsOneWidget);
      expect(find.text('45-Degree Leg Press'), findsOneWidget);
      expect(find.text('40 kg × 12'), findsNWidgets(2));
      expect(find.text('50 kg × 8'), findsOneWidget);
      expect(find.text('TOP SET'), findsOneWidget);
      expect(find.text('RIR 0'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Seated Chest Press'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      await tester.scrollUntilVisible(
        find.text('1 exercise skipped'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Easy Walk / Cooldown'), findsOneWidget);
      expect(
        find.text('20 min · incline 3 · 3.6 km/h · ≈ 1.2 km'),
        findsOneWidget,
      );
      expect(find.text('021 · Cable Crunch (Rope)'), findsOneWidget);
    });

    testWidgets('a session that is gone shows a note', (tester) async {
      await pump(tester, '/history/2026-12-01');
      expect(
        find.text('This session no longer exists (it may have been reset).'),
        findsOneWidget,
      );
    });
  });

  group('body weight', () {
    testWidgets('a failed load says so instead of spinning', (tester) async {
      await pump(
        tester,
        '/weight',
        weights: FakeBodyWeightRepository()..failWatch = true,
      );
      expect(find.text('Could not load your weigh-ins.'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('saves today and corrects with the stepper', (tester) async {
      final weights = FakeBodyWeightRepository();
      await pump(tester, '/weight', weights: weights);
      expect(find.text('NOT LOGGED'), findsOneWidget);
      expect(findNumber('70'), findsOneWidget); // default without data

      await tester.tap(find.bySemanticsLabel(RegExp('^Increase body weight')));
      await tester.pumpAndSettle();
      expect(findNumber('70.1'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(weights.entries.single.date, '2026-12-24');
      expect(weights.entries.single.weightKg, 70.1);
      expect(find.text('SAVED'), findsOneWidget);
      expect(find.text('Saved'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('shows the trend from Rust and edits an entry', (tester) async {
      final weights = FakeBodyWeightRepository(const [
        BodyWeightEntry(date: '2026-12-10', weightKg: 75),
        BodyWeightEntry(date: '2026-12-17', weightKg: 74),
        BodyWeightEntry(date: '2026-12-23', weightKg: 73.4),
      ]);
      await pump(tester, '/weight', weights: weights);
      // Starts from the latest entry.
      expect(findNumber('73.4'), findsOneWidget);
      expect(find.text('\u22120.6 kg'), findsOneWidget); // from previous
      expect(find.text('\u22121.6 kg'), findsNWidgets(2)); // 7 days, start
      expect(find.textContaining('7-day average: 73.7 kg'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Wed, Dec 23'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Wed, Dec 23'));
      await tester.pumpAndSettle();
      expect(find.text('Wednesday, December 23, 2026'), findsOneWidget);
      await tester.tap(find.text('Delete this weigh-in'));
      await tester.pumpAndSettle();
      expect(weights.entries.map((e) => e.date), ['2026-12-10', '2026-12-17']);
    });

    testWidgets('weekly weigh-ins: chart, trend and another date', (
      tester,
    ) async {
      // The owner's Saturday weigh-ins (2026-12-24).
      final weights = FakeBodyWeightRepository(const [
        BodyWeightEntry(date: '2026-12-04', weightKg: 138),
        BodyWeightEntry(date: '2026-12-12', weightKg: 133),
      ]);
      await pump(tester, '/weight', weights: weights);
      expect(find.text('Weight'), findsOneWidget);
      expect(find.text('Weight trend'), findsOneWidget);
      expect(find.text('2 weigh-ins · since December 4'), findsOneWidget);

      // Saturday 19 Dec, entered afterwards.
      await tester.scrollUntilVisible(
        find.text('Other date'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Other date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('19'));
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      expect(find.text('Saturday, December 19, 2026'), findsOneWidget);
      expect(find.text('Delete this weigh-in'), findsNothing);
      // Starts from the closest weigh-in (12 Dec).
      expect(findNumber('133'), findsWidgets);
      for (var n = 0; n < 30; n++) {
        await tester.tap(
          find.bySemanticsLabel(RegExp('^Decrease body weight')).last,
        );
      }
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
      await tester.pumpAndSettle();
      expect(
        weights.entries.map((e) => (e.date, e.weightKg)),
        contains(('2026-12-19', 130.0)),
      );
      await tester.scrollUntilVisible(
        find.text('Weight trend'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('3 weigh-ins · since December 4'), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(WeightChart)).label,
        contains(
          'Body weight chart: Dec 4: 138 kg, Dec 12: 133 kg, Dec 19: 130 kg',
        ),
      );
      expect(find.text('\u22123 kg'), findsNWidgets(2)); // previous, 7 days
      expect(find.text('\u22128 kg'), findsOneWidget); // since the start
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}
