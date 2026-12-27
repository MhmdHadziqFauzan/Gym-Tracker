import 'dart:async';

import 'package:gymtracker/app/theme.dart';

/// Endless animations (moving exercise pictures, glows) would keep
/// `pumpAndSettle` waiting forever.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  Motion.ambient = false;
  await testMain();
}
