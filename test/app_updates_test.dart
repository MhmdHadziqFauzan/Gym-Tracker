/// In-app updates: reading GitHub releases, when to ask, and the download
/// against a local server.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/data/app_updates.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final apk = List.generate(300000, (i) => i % 251);
  late HttpServer server;
  late Directory dir;
  late DateTime now;
  late AppUpdates updates;
  late Map<String, Object?> release;
  late List<int> served;
  var status = 200;
  var checks = 0;

  setUp(() async {
    // Real requests, to this machine only.
    HttpOverrides.global = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final base = 'http://127.0.0.1:${server.port}';
    dir = await Directory.systemTemp.createTemp('updates_test');
    now = DateTime(2026, 12, 28, 18);
    status = 200;
    checks = 0;
    served = apk;
    release = {
      'tag_name': 'v1.2.0',
      'body':
          '## Features\n\n- **Popup** for [updates](https://x.y)\n\n'
          '## Install\n\nDownload it',
      'assets': [
        {
          'name': 'gym-tracker.apk',
          'browser_download_url': '$base/dl/v1.2.0/gym-tracker.apk',
          'size': apk.length,
          'digest': 'sha256:${sha256.convert(apk)}',
        },
      ],
    };
    server.listen((r) async {
      if (r.uri.path == '/latest') {
        checks++;
        r.response.statusCode = status;
        r.response.write(jsonEncode(release));
      } else {
        r.response.add(served);
      }
      await r.response.close();
    });
    updates = AppUpdates(
      latest: '$base/latest',
      downloads: '$base/dl/',
      now: () => now,
      cacheDir: () async => dir,
      memoryDir: () async => dir,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('gymtracker/update'),
          (call) async => call.method == 'version' ? '1.1.0' : null,
        );
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('compares versions by number', () {
    expect(isNewerVersion('v1.10.0', '1.9.3'), isTrue);
    expect(isNewerVersion('1.1.0', '1.1.0'), isFalse);
    expect(isNewerVersion('1.0.9', '1.1.0'), isFalse);
    expect(isNewerVersion('nightly', '1.1.0'), isFalse);
  });

  test('finds a newer release with readable notes', () async {
    final found = (await updates.check())!;
    expect(found.version, '1.2.0');
    expect(found.notes, ['• Popup for updates']);
    release['tag_name'] = 'v1.1.0';
    expect(await updates.check(), isNull);
  });

  test('no release yet means up to date; other errors are reported', () async {
    status = 404;
    expect(await updates.check(), isNull);
    status = 500;
    await expectLater(updates.check(), throwsA(isA<HttpException>()));
    expect(await updates.checkQuietly(), isNull);
  });

  test('ignores an APK from another address', () async {
    ((release['assets']! as List).single as Map)['browser_download_url'] =
        'https://example.com/gym-tracker.apk';
    expect(await updates.check(), isNull);
  });

  test('looks once a day when up to date', () async {
    release['tag_name'] = 'v1.1.0';
    expect(await updates.checkQuietly(), isNull);
    release['tag_name'] = 'v1.2.0';
    expect(await updates.checkQuietly(), isNull);
    expect(checks, 1);
    now = now.add(const Duration(hours: 25));
    expect((await updates.checkQuietly())!.version, '1.2.0');
  });

  test('"Later" waits three days, unless something newer comes', () async {
    await updates.remindLater((await updates.checkQuietly())!);
    now = now.add(const Duration(days: 2));
    expect(await updates.checkQuietly(), isNull);
    release['tag_name'] = 'v1.3.0';
    expect((await updates.checkQuietly())!.version, '1.3.0');
    release['tag_name'] = 'v1.2.0';
    now = now.add(const Duration(days: 2));
    expect((await updates.checkQuietly())!.version, '1.2.0');
  });

  test('downloads and checks the APK', () async {
    final found = (await updates.check())!;
    var progress = 0.0;
    final file = await updates.download(
      found,
      onProgress: (v) => progress = v,
      cancel: DownloadCancel(),
    );
    expect(await file.readAsBytes(), apk);
    expect(progress, 1);
  });

  test('a damaged or cancelled download leaves nothing behind', () async {
    final found = (await updates.check())!;
    final file = File('${dir.path}/updates/gym-tracker.apk');
    served = [...apk]..[10] = 0;
    await expectLater(
      updates.download(found, onProgress: (_) {}, cancel: DownloadCancel()),
      throwsFormatException,
    );
    expect(file.existsSync(), isFalse);
    served = apk;
    await expectLater(
      updates.download(
        found,
        onProgress: (_) {},
        cancel: DownloadCancel()..cancelled = true,
      ),
      throwsA(isA<DownloadCancelled>()),
    );
    expect(file.existsSync(), isFalse);
  });
}
