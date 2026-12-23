import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/src/rust/api/simple.dart';
import 'package:gymtracker/src/rust/frb_generated.dart';
import 'package:integration_test/integration_test.dart';

/// Runs on a device: proves the native Rust library is bundled and callable.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => await RustLib.init());

  test('calls the real Rust hello()', () {
    expect(hello(), startsWith('Halo dari Rust'));
  });
}
