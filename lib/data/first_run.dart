import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Remembers on this phone whether the welcome pages were shown.
class FirstRun {
  FirstRun({
    required this.welcomeSeen,
    this.dir = getApplicationSupportDirectory,
  });

  bool welcomeSeen;
  final Future<Directory> Function() dir;

  static Future<File> _file(Future<Directory> Function() dir) async =>
      File('${(await dir()).path}/welcome_seen');

  /// Somebody who is already signed in is no new user.
  static Future<FirstRun> load({
    required bool signedIn,
    Future<Directory> Function() dir = getApplicationSupportDirectory,
  }) async {
    var seen = true;
    try {
      seen = await (await _file(dir)).exists();
    } on Object catch (e) {
      debugPrint('Welcome state not read: $e');
    }
    final run = FirstRun(welcomeSeen: seen, dir: dir);
    if (signedIn && !seen) await run.markWelcomeSeen();
    return run;
  }

  Future<void> markWelcomeSeen() async {
    welcomeSeen = true;
    try {
      await (await _file(dir)).writeAsString('1');
    } on Object catch (e) {
      debugPrint('Welcome state not saved: $e');
    }
  }
}
