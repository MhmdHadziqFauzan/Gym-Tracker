import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/features/auth/login_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpLogin(WidgetTester tester, {required bool simulation}) =>
      tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: LoginScreen(showSimulation: simulation)),
        ),
      );

  testWidgets('simulation login is prefilled with Fauzan', (tester) async {
    await pumpLogin(tester, simulation: true);
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(find.text('Simulation mode (debug)'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'Fauzan');
    expect(find.text('Sign in (simulation)'), findsOneWidget);
  });

  testWidgets('release builds hide the simulation login', (tester) async {
    await pumpLogin(tester, simulation: false);
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(find.text('Simulation mode (debug)'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });
}
