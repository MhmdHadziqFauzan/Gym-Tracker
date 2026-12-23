import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/app/app.dart';

void main() {
  testWidgets('foundation screen shows Rust and Firebase status', (
    tester,
  ) async {
    await tester.pumpWidget(
      const GymTrackerApp(
        rustGreeting: 'Halo dari Rust (gym_core 0.1.0)',
        firebaseProjectId: 'demo-project',
      ),
    );

    expect(find.text('Gym Tracker'), findsOneWidget);
    expect(find.text('Halo dari Rust (gym_core 0.1.0)'), findsOneWidget);
    expect(find.text('Terhubung ke demo-project'), findsOneWidget);
  });
}
