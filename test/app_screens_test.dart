/// Opens every screen of the whole app with demo data. With the environment
/// variable SCREENSHOTS set to a folder it also saves them as PNG:
/// `SCREENSHOTS=docs/screenshots flutter test test/app_screens_test.dart`
@TestOn('vm')
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/app/widgets/exercise_motion.dart';
import 'package:gymtracker/app/app.dart';
import 'package:gymtracker/app/launch_intro.dart';
import 'package:gymtracker/app/router.dart';
import 'package:gymtracker/app/theme.dart';
import 'package:gymtracker/app/widgets/swipe_to_confirm.dart';
import 'package:gymtracker/data/first_run.dart';
import 'package:gymtracker/data/rest_alerts.dart';
import 'package:gymtracker/features/session/rest_timer.dart';
import 'package:gymtracker/features/session/session_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/demo.dart';
import 'support/fakes.dart';
import 'support/rust_host.dart';

final _folder = Platform.environment['SCREENSHOTS'];

class _TappedAlert extends NoRestAlerts {
  bool tapped = false;

  @override
  Future<bool> openedByAlert() async {
    final was = tapped;
    tapped = false;
    return was;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initRustHost();
    if (_folder == null) return;
    // Tests use a placeholder font unless the real ones are loaded.
    final flutter = Platform.environment['FLUTTER_ROOT'] ?? 'C:/dev/flutter';
    final fonts = '$flutter/bin/cache/artifacts/material_fonts';
    Future<ByteData> read(String path) async =>
        ByteData.sublistView(await File(path).readAsBytes());
    for (final (family, files) in [
      (
        'Roboto',
        [
          '$fonts/roboto-regular.ttf',
          '$fonts/roboto-medium.ttf',
          '$fonts/roboto-bold.ttf',
        ],
      ),
      ('MaterialIcons', ['$fonts/materialicons-regular.otf']),
      ('Archivo', ['assets/fonts/Archivo.ttf']),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        loader.addFont(read(f));
      }
      await loader.load();
    }
  });

  final boundary = GlobalKey();

  Future<ProviderContainer> open(
    WidgetTester tester,
    Demo demo,
    String route, {
    bool signedIn = true,
    double textScale = 1,
    double height = 2400,
  }) async {
    tester.view.physicalSize = Size(1080, height);
    tester.view.devicePixelRatio = 2.625;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: demo.app(UniqueKey(), signedIn: signedIn),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GymTrackerApp)),
    );
    container.read(routerProvider).go(route);
    // Assets and the Rust core answer outside the fake clock.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
    }
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    if (_folder == null) return;
    await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage(pixelRatio: 1.4);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$_folder/$name.png').create(recursive: true);
      await File('$_folder/$name.png').writeAsBytes(png!.buffer.asUint8List());
    });
  }

  for (final (name, route, today) in [
    ('today', '/today', null),
    ('today-done', '/today', 'finished'),
    ('today-rest', '/today', 'rest'),
    ('history', '/history', null),
    ('progress', '/progress', null),
    ('weight', '/weight', null),
    ('catalog', '/catalog', null),
    ('equipment', '/catalog/E01', null),
    ('exercise', '/exercise/022', null),
    ('settings', '/settings', null),
    ('program-day', '/settings/program/thu', null),
    ('session', '/session', 'started'),
    ('paused', '/session', 'paused'),
    ('summary', '/session', 'finished'),
    ('session-detail', '/history/2026-12-22', null),
  ]) {
    testWidgets('$name opens and scrolls without errors', (tester) async {
      final demo = (await tester.runAsync(() => Demo.load(today: today)))!;
      await open(tester, demo, route);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await shoot(tester, name);

      final list = find.byType(Scrollable);
      if (list.evaluate().isNotEmpty) {
        await tester.fling(list.first, const Offset(0, -900), 2000);
        await tester.pumpAndSettle();
        await shoot(tester, '$name-2');
        await tester.fling(list.first, const Offset(0, -2500), 5000);
        await tester.pumpAndSettle();
        await shoot(tester, '$name-3');
      }
    });

    testWidgets('$name fits large text', (tester) async {
      final demo = (await tester.runAsync(() => Demo.load(today: today)))!;
      await open(tester, demo, route, textScale: 1.3);
    });
  }

  testWidgets('login', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!;
    await open(tester, demo, '/login', signedIn: false);
    expect(find.text('Sign in with Google'), findsOneWidget);
    await shoot(tester, 'login');
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('a new user gets the welcome pages once ($scale)', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('welcome');
      addTearDown(() => dir.deleteSync(recursive: true));
      final demo = (await tester.runAsync(Demo.load))!
        ..firstRun = FirstRun(welcomeSeen: false, dir: () async => dir);
      final container = await open(
        tester,
        demo,
        '/today',
        signedIn: false,
        textScale: scale,
      );
      expect(find.textContaining('Welcome to'), findsOneWidget);
      if (scale == 1) await shoot(tester, 'welcome-1');
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      if (scale == 1) await shoot(tester, 'welcome-2');
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      if (scale == 1) await shoot(tester, 'welcome-3');
      // Back goes to the page before.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Know what comes next'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Get started'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(find.text('Sign in with Google'), findsOneWidget);
      container.read(routerProvider).go('/today');
      await tester.pumpAndSettle();
      expect(find.text('Sign in with Google'), findsOneWidget);
      final next = await tester.runAsync(
        () => FirstRun.load(signedIn: false, dir: () async => dir),
      );
      expect(next!.welcomeSeen, isTrue);
    });
  }

  testWidgets('the welcome pages from Settings return there', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!;
    await open(tester, demo, '/settings');
    await tester.scrollUntilVisible(find.text('Welcome pages'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Welcome pages'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.text('Skip')));
    await tester.pumpAndSettle();
    expect(find.text('Welcome pages'), findsOneWidget);
  });

  testWidgets('the launch animation opens up to the app', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!..intro = true;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(key: boundary, child: demo.app(UniqueKey())),
    );
    final logo = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is LogoPainter,
    );
    expect(logo, findsOneWidget);
    await shoot(tester, 'intro-0000');
    await tester.pump();
    for (var ms = 100; ms < 2000; ms += 100) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(logo, findsOneWidget);
      await shoot(tester, 'intro-${'$ms'.padLeft(4, '0')}');
    }
    await tester.pumpAndSettle();
    expect(logo, findsNothing);
    expect(find.text('Start workout'), findsOneWidget);
  });

  testWidgets('a tap skips the launch animation', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!..intro = true;
    await tester.pumpWidget(demo.app(UniqueKey()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(const Offset(200, 200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is LogoPainter,
      ),
      findsNothing,
    );
  });

  testWidgets('a tap on "Rest over" opens the workout and ends the rest', (
    tester,
  ) async {
    final demo = (await tester.runAsync(() => Demo.load(today: 'started')))!;
    final alerts = _TappedAlert();
    demo.alerts = alerts;
    final container = await open(tester, demo, '/today');
    expect(find.byType(SessionScreen), findsNothing);
    container.read(restTimerProvider.notifier).start(60, next: 'set 2');
    await tester.pump(const Duration(seconds: 1));

    alerts.tapped = true;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.byType(SessionScreen), findsOneWidget);
    expect(container.read(restTimerProvider), isNull);
  });

  testWidgets('full-screen rest timer', (tester) async {
    final demo = (await tester.runAsync(() => Demo.load(today: 'started')))!;
    final container = await open(tester, demo, '/session');
    container
        .read(restTimerProvider.notifier)
        .start(120, next: 'Seated Chest Press, set 2');
    await tester.pump();
    await tester.pump(Motion.slow);
    await shoot(tester, 'session-rest');
    await tester.tap(find.byType(RestBanner));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2:00'), findsWidgets);
    await shoot(tester, 'rest');
    await tester.tap(find.text('Skip rest'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Skip rest'), findsNothing);
    expect(container.read(restTimerProvider), isNull);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('add exercise: machines, then variations ($scale)', (
      tester,
    ) async {
      final demo = (await tester.runAsync(() => Demo.load(today: 'started')))!;
      await open(tester, demo, '/session', textScale: scale);
      await tester.tap(find.text('See all machines'));
      await tester.pumpAndSettle();
      await shoot(tester, 'machines');
      await tester.scrollUntilVisible(
        find.text('Add exercise'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(find.text('Add exercise'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();
      if (scale == 1) await shoot(tester, 'add-machine');
      await tester.tap(find.text('Lat Pulldown').last);
      await tester.pumpAndSettle();
      expect(find.text('001 · Lat Pulldown'), findsOneWidget);
      if (scale == 1) await shoot(tester, 'add-variation');
    });
  }

  for (final height in [2400.0, 2180.0, 1950.0]) {
    testWidgets('the moving illustration stays on a $height px screen', (
      tester,
    ) async {
      final demo = (await tester.runAsync(() => Demo.load(today: 'started')))!;
      await open(tester, demo, '/session', height: height);
      await tester.tap(find.textContaining('Start at'));
      await tester.pumpAndSettle();
      final motion = tester.getSize(find.byType(ExerciseMotion));
      expect(motion.shortestSide, greaterThan(90));
      await shoot(tester, 'stage-${height.round()}');
    });
  }

  for (final scale in [1.0, 1.6]) {
    testWidgets('the workout clock opens at text scale $scale', (tester) async {
      final demo = (await tester.runAsync(() => Demo.load(today: 'started')))!;
      await open(tester, demo, '/session', textScale: scale);
      await tester.tap(find.byTooltip('Workout time'));
      // The dot never stops, so nothing settles.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('01 : 05 : 00'), findsOneWidget);
      if (scale == 1) await shoot(tester, 'clock');
      await tester.tapAt(const Offset(20, 60));
      await tester.pumpAndSettle();
      expect(find.text('01 : 05 : 00'), findsNothing);
    });

    testWidgets('the pause page fits at text scale $scale', (tester) async {
      final demo = (await tester.runAsync(() => Demo.load(today: 'paused')))!;
      await open(tester, demo, '/session', textScale: scale);
      expect(find.text('8:04'), findsOneWidget);
      expect(find.byTooltip('Resume workout'), findsOneWidget);
    });
  }

  testWidgets('warm-up sheet and record animation', (tester) async {
    final demo = (await tester.runAsync(() => Demo.load(today: 'started')))!;
    await open(tester, demo, '/session');
    await tester.tap(find.textContaining('Start at'));
    await tester.pumpAndSettle();
    await shoot(tester, 'stage');
    await tester.tap(find.textContaining('Warm-up'));
    await tester.pumpAndSettle();
    expect(find.text('Warm-up'), findsWidgets);
    await shoot(tester, 'warmup');
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();

    // The best values come from the Rust core, outside the fake clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    // Heavier than ever: saving celebrates and still logs the sets.
    await tester.tap(find.bySemanticsLabel(RegExp('^Increase')).first);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(SwipeToConfirm), const Offset(500, 0));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('New record!'), findsOneWidget);
    await shoot(tester, 'record');
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('New record!'), findsNothing);
    expect(demo.repo.logged, isNotEmpty);
    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('update popup on Today ($scale)', (tester) async {
      final demo = (await tester.runAsync(Demo.load))!;
      final updates = demo.updates = FakeAppUpdates();
      await open(tester, demo, '/today', textScale: scale);
      expect(find.text('Update available'), findsOneWidget);
      expect(find.text('Version 1.2.0 · 66 MB'), findsOneWidget);
      if (scale == 1) await shoot(tester, 'update');

      await tester.tap(find.text('Update now'));
      await tester.pump();
      updates.progress(0.42);
      await tester.pump();
      expect(find.text('42% of 66 MB'), findsOneWidget);
      if (scale == 1) await shoot(tester, 'update-download');
      updates.finish();
      await tester.pumpAndSettle();
      expect(find.text('Ready to install'), findsOneWidget);
      expect(updates.installed, 1);

      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text('Ready to install'), findsNothing);
      expect(updates.postponed, ['1.2.0']);
    });
  }

  testWidgets('no update popup during a workout', (tester) async {
    final demo = (await tester.runAsync(() => Demo.load(today: 'started')))!;
    demo.updates = FakeAppUpdates();
    await open(tester, demo, '/session');
    expect(find.text('Update available'), findsNothing);
  });

  testWidgets('settings write only what changed', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!;
    await open(tester, demo, '/settings');
    await tester.tap(find.byType(Switch).first);
    await tester.tap(find.text('90 s'));
    await tester.pumpAndSettle();
    expect(demo.users.settings, [
      {'keepScreenOn': false},
      {'restSeconds': 90},
    ]);
  });

  testWidgets('a custom rest time', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!;
    await open(tester, demo, '/settings');
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '75');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(demo.users.settings, [
      {'restSeconds': 75},
    ]);
  });

  testWidgets('progressive overload per machine is the last section', (
    tester,
  ) async {
    final demo = (await tester.runAsync(Demo.load))!;
    await open(tester, demo, '/progress');
    await tester.scrollUntilVisible(
      find.textContaining('Show all'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Track your progressive overload'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_right_alt_rounded), findsWidgets);
    expect(find.textContaining('Heaviest '), findsWidgets);
    await shoot(tester, 'overload');
    await tester.ensureVisible(find.textContaining('Show all'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Show all'));
    await tester.pumpAndSettle();
    expect(find.text('Show less', skipOffstage: false), findsOneWidget);
  });

  testWidgets('protein is added with one tap', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!;
    await open(tester, demo, '/today');
    await tester.scrollUntilVisible(
      find.text('+20'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('+20'));
    await tester.pump();
    expect(demo.nutrition.added, [(20, 0)]);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('any amount can be added or taken off ($scale)', (
      tester,
    ) async {
      final demo = (await tester.runAsync(Demo.load))!;
      await open(tester, demo, '/today', textScale: scale);
      final protein = find.bySemanticsLabel(RegExp('^Enter protein amount'));
      await tester.scrollUntilVisible(
        find.text('+1000'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(protein);
      await tester.pumpAndSettle();
      if (scale == 1) await shoot(tester, 'fuel');
      for (final label in ['+5', '+20', '+100', '+200', '+500', '+1000']) {
        expect(find.text(label), findsOneWidget);
      }

      await tester.tap(protein);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '32');
      await tester.pump();
      // 85 g so far.
      expect(find.text('= 117 g'), findsOneWidget);
      expect(find.text('= 53 g'), findsOneWidget);
      if (scale == 1) await shoot(tester, 'fuel-amount');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      // Taking off stops at zero.
      await tester.tap(protein);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '900');
      await tester.pump();
      await tester.tap(find.text('Subtract'));
      await tester.pumpAndSettle();
      expect(demo.nutrition.added, [(32, 0), (-85, 0)]);
      expect(find.text('85 g protein removed'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('the week strip marks workouts and rest days', (tester) async {
    final demo = (await tester.runAsync(Demo.load))!;
    await open(tester, demo, '/today');
    // Thursday: Full Body on Monday, Push on Tuesday, nothing on Wednesday.
    expect(find.bySemanticsLabel('Mon 21, Full Body'), findsOneWidget);
    expect(find.text('Fb'), findsOneWidget);
    expect(find.text('Ph'), findsOneWidget);
    expect(find.bySemanticsLabel('Wed 23, rest day'), findsOneWidget);
    expect(find.text('R'), findsOneWidget);
    // Today and later are open.
    expect(find.bySemanticsLabel('Thu 24, no workout'), findsOneWidget);
    expect(find.bySemanticsLabel('Fri 25, no workout'), findsOneWidget);
  });
}
