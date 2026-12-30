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

import 'support/rust_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final apk = List.generate(300000, (i) => i % 251);
  setUpAll(initRustHost);
  late HttpServer server;
  late Directory dir;
  late DateTime now;
  late AppUpdates updates;
  late Map<String, Object?> release;
  late List<int> served;
  late List<int> servedPatch;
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
        r.response.add(r.uri.path.endsWith('.patch') ? servedPatch : served);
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
          (call) async => switch (call.method) {
            'version' => '1.1.0',
            'apk' => '${dir.path}/installed.apk',
            _ => null,
          },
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
    expect(isNewerVersion('1.1.7.1', '1.1.7'), isTrue);
    expect(isNewerVersion('1.1.8', '1.1.7.1'), isTrue);
    expect(isNewerVersion('1.1.7', '1.1.7.1'), isFalse);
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

  test('looks once per date when up to date', () async {
    release['tag_name'] = 'v1.1.0';
    expect(await updates.checkQuietly(), isNull);
    release['tag_name'] = 'v1.2.0';
    expect(await updates.checkQuietly(), isNull);
    expect(checks, 1);
    // Earlier in the evening, but a new day.
    now = now.add(const Duration(hours: 23));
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

  group('a small update', () {
    // Made with rust/examples/make_patch.rs.
    final oldApk = File('test/support/patch/old.bin').readAsBytesSync();
    final newApk = File('test/support/patch/new.bin').readAsBytesSync();
    final patch = File('test/support/patch/update.patch').readAsBytesSync();

    setUp(() {
      served = newApk;
      servedPatch = patch;
      final assets = release['assets']! as List;
      final full = assets.single as Map<String, Object>;
      final url = full['browser_download_url']! as String;
      full['size'] = newApk.length;
      full['digest'] = 'sha256:${sha256.convert(newApk)}';
      for (final from in ['1.0.0', '1.1.0']) {
        final name = 'update-from-$from.patch';
        assets.add({
          'name': name,
          'browser_download_url': url.replaceFirst('gym-tracker.apk', name),
          'size': patch.length,
          'digest': 'sha256:${sha256.convert(patch)}',
        });
      }
    });

    Future<File> download(AppRelease release) =>
        updates.download(release, onProgress: (_) {}, cancel: DownloadCancel());

    test('builds the new APK on the installed one', () async {
      File('${dir.path}/installed.apk').writeAsBytesSync(oldApk);
      final found = (await updates.check())!;
      expect(found.patch!.url.path, endsWith('update-from-1.1.0.patch'));
      expect(found.downloadBytes, patch.length);
      expect(await (await download(found)).readAsBytes(), newApk);
    });

    test('that does not fit leaves the full download', () async {
      File('${dir.path}/installed.apk').writeAsBytesSync([...oldApk]..[5] ^= 1);
      final found = (await updates.check())!;
      await expectLater(download(found), throwsA(isA<PatchFailed>()));
      expect(Directory('${dir.path}/updates').listSync(), isEmpty);
      final full = found.withoutPatch();
      expect(full.downloadBytes, newApk.length);
      expect(await (await download(full)).readAsBytes(), newApk);
    });

    test('for another version is ignored', () async {
      final assets = release['assets']! as List;
      assets.removeLast();
      expect((await updates.check())!.patch, isNull);
    });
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
