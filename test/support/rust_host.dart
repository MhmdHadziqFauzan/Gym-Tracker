import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/src/rust/frb_generated.dart';

/// Loads the host build of the Rust crate (`cd rust && cargo build`; CI does
/// this before `flutter test`). Call once per test file, in `setUpAll`.
Future<void> initRustHost() async {
  final name = Platform.isWindows
      ? 'gym_core.dll'
      : Platform.isMacOS
      ? 'libgym_core.dylib'
      : 'libgym_core.so';
  final path = 'rust/target/debug/$name';
  if (!File(path).existsSync()) {
    fail('Missing $path. Run `cargo build` in rust/ first.');
  }
  await RustLib.init(externalLibrary: ExternalLibrary.open(path));
}
