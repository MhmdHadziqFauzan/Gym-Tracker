import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/app/app.dart';
import 'package:gymtracker/src/rust/api/simple.dart';
import 'package:gymtracker/src/rust/frb_generated.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => await RustLib.init());

  testWidgets('calls the real Rust hello()', (tester) async {
    await tester.pumpWidget(
      GymTrackerApp(rustGreeting: hello(), firebaseProjectId: 'test'),
    );
    expect(find.textContaining('Halo dari Rust'), findsOneWidget);
  });
}
