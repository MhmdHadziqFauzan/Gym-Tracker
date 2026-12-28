import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// A published version of the app (a GitHub Release with an APK).
class AppRelease {
  const AppRelease({
    required this.version,
    required this.notes,
    required this.url,
    required this.sizeBytes,
    this.sha256,
  });

  final String version;

  /// What is new, one line each, without Markdown.
  final List<String> notes;
  final Uri url;
  final int sizeBytes;

  /// Hex checksum from GitHub; `null` when it gives none.
  final String? sha256;

  static const assetName = 'gym-tracker.apk';

  /// Reads the GitHub API answer. `null` without a usable APK: it must be
  /// named [assetName] and come from [downloads].
  static AppRelease? fromGitHub(
    Map<String, dynamic> json, {
    required String downloads,
  }) {
    final tag = json['tag_name'];
    if (tag is! String || parseVersion(tag) == null) return null;
    for (final asset in (json['assets'] as List?) ?? const []) {
      if (asset
          case {
            'name': assetName,
            'browser_download_url': final String url,
            'size': final int size,
          }
          when url.startsWith(downloads)) {
        final digest = asset['digest'];
        return AppRelease(
          version: tag.replaceFirst(RegExp('^v'), ''),
          notes: plainNotes(json['body'] as String? ?? ''),
          url: Uri.parse(url),
          sizeBytes: size,
          sha256: digest is String && digest.startsWith('sha256:')
              ? digest.substring(7).toLowerCase()
              : null,
        );
      }
    }
    return null;
  }

  /// The release notes as plain lines, up to the install instructions.
  static List<String> plainNotes(String markdown) {
    final lines = <String>[];
    for (final raw in markdown.split('\n')) {
      final line = raw.trim();
      if (RegExp(r'^#+\s*install', caseSensitive: false).hasMatch(line)) break;
      if (line.isEmpty || line.startsWith('#')) continue;
      lines.add(
        line
            .replaceFirst(RegExp(r'^[-*]\s+'), '• ')
            .replaceAll(RegExp(r'\*\*|`'), '')
            .replaceAllMapped(
              RegExp(r'\[([^\]]+)\]\([^)]*\)'),
              (m) => m.group(1)!,
            ),
      );
    }
    return lines;
  }
}

/// "v1.2.0" or "1.2.0" → [1, 2, 0]; `null` when it is no plain version.
List<int>? parseVersion(String text) {
  final m = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)$').firstMatch(text.trim());
  return m == null ? null : [for (var i = 1; i <= 3; i++) int.parse(m[i]!)];
}

bool isNewerVersion(String candidate, String installed) {
  final a = parseVersion(candidate);
  final b = parseVersion(installed);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

/// Lets a running download be stopped.
class DownloadCancel {
  bool cancelled = false;
}

class DownloadCancelled implements Exception {}

/// Finds new versions on GitHub Releases, downloads the APK and hands it to
/// the Android installer. Android itself only accepts an update signed with
/// the same key as the installed app.
class AppUpdates {
  AppUpdates({
    this.latest = 'https://api.github.com/repos/MhmdHadziqFauzan/Gym-Tracker/releases/latest',
    this.downloads =
        'https://github.com/MhmdHadziqFauzan/Gym-Tracker/releases/download/',
    this.now = DateTime.now,
    this.cacheDir = getTemporaryDirectory,
    this.memoryDir = getApplicationSupportDirectory,
  });

  final String latest;
  final String downloads;
  final DateTime Function() now;
  final Future<Directory> Function() cacheDir;
  final Future<Directory> Function() memoryDir;

  static const _channel = MethodChannel('gymtracker/update');
  static const checkEvery = Duration(days: 1);
  static const remindAfter = Duration(days: 3);

  Future<String?> installedVersion() async {
    try {
      return await _channel.invokeMethod<String>('version');
    } on Object {
      return null;
    }
  }

  /// The newer version, or `null` when the app is up to date. Throws when
  /// GitHub cannot be reached.
  Future<AppRelease?> check() async {
    final installed = await installedVersion();
    if (installed == null) return null;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = 'app-updater';
    try {
      final request = await client.getUrl(Uri.parse(latest));
      request.headers.set('Accept', 'application/vnd.github+json');
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      // Nothing published yet.
      if (response.statusCode == HttpStatus.notFound) return null;
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('GitHub answered ${response.statusCode}');
      }
      final json = jsonDecode(
        await utf8.decodeStream(response).timeout(const Duration(seconds: 15)),
      );
      final release = AppRelease.fromGitHub(
        json as Map<String, dynamic>,
        downloads: downloads,
      );
      return release != null && isNewerVersion(release.version, installed)
          ? release
          : null;
    } finally {
      client.close(force: true);
    }
  }

  /// The quiet check when the app opens: once a day, and not again for a few
  /// days after "Later". Never throws (the gym may have no signal).
  Future<AppRelease?> checkQuietly() async {
    try {
      final memory = await _readMemory();
      final checked = _time(memory['checkedAt']);
      if (checked != null && _within(checked, checkEvery)) return null;
      final release = await check();
      if (release == null) {
        await _writeMemory({
          ...memory,
          'checkedAt': now().millisecondsSinceEpoch,
        });
        return null;
      }
      final later = _time(memory['laterAt']);
      if (memory['later'] == release.version &&
          later != null &&
          _within(later, remindAfter)) {
        return null;
      }
      return release;
    } on Object catch (e) {
      debugPrint('Update check skipped: $e');
      return null;
    }
  }

  /// "Later" was tapped.
  Future<void> remindLater(AppRelease release) async {
    final at = now().millisecondsSinceEpoch;
    try {
      await _writeMemory({
        'checkedAt': at,
        'later': release.version,
        'laterAt': at,
      });
    } on Object catch (e) {
      debugPrint('Update reminder not saved: $e');
    }
  }

  /// Downloads the APK and checks it. [onProgress] gets 0..1.
  Future<File> download(
    AppRelease release, {
    required ValueChanged<double> onProgress,
    required DownloadCancel cancel,
  }) async {
    final dir = Directory('${(await cacheDir()).path}/updates');
    // Only ever one APK: older ones are of no use.
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final file = File('${dir.path}/${AppRelease.assetName}');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = 'app-updater';
    final out = file.openWrite();
    try {
      final response = await (await client.getUrl(release.url))
          .close()
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Download answered ${response.statusCode}');
      }
      Digest? digest;
      final hash = sha256.startChunkedConversion(
        ChunkedConversionSink.withCallback((d) => digest = d.single),
      );
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        if (cancel.cancelled) throw DownloadCancelled();
        received += chunk.length;
        if (received > release.sizeBytes) break;
        hash.add(chunk);
        out.add(chunk);
        // Keeps a fast download from piling up in memory.
        await out.flush();
        onProgress(received / release.sizeBytes);
      }
      hash.close();
      if (cancel.cancelled) throw DownloadCancelled();
      if (received != release.sizeBytes ||
          (release.sha256 != null && digest.toString() != release.sha256)) {
        throw const FormatException('The download is damaged');
      }
      await out.close();
      return file;
    } on Object {
      await out.close().catchError((_) {});
      if (await file.exists()) await file.delete();
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  /// Opens the Android installer, which asks for confirmation.
  Future<void> install(File apk) =>
      _channel.invokeMethod<void>('install', apk.path);

  // -- What was checked and postponed, on this phone only. ---------------

  Future<File> _memoryFile() async =>
      File('${(await memoryDir()).path}/updates.json');

  Future<Map<String, dynamic>> _readMemory() async {
    final file = await _memoryFile();
    if (!await file.exists()) return {};
    try {
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } on Object {
      return {};
    }
  }

  Future<void> _writeMemory(Map<String, dynamic> memory) async =>
      (await _memoryFile()).writeAsString(jsonEncode(memory));

  static DateTime? _time(Object? ms) =>
      ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;

  bool _within(DateTime at, Duration window) {
    final age = now().difference(at);
    // A clock set back does not block the check forever.
    return !age.isNegative && age < window;
  }
}
