import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/app_updates.dart';

final appUpdatesProvider = Provider<AppUpdates>((ref) => AppUpdates());

/// Debug builds are signed with another key, so they cannot be updated.
final autoUpdateCheckProvider = Provider<bool>((ref) => kReleaseMode);

final installedVersionProvider = FutureProvider<String?>(
  (ref) => ref.watch(appUpdatesProvider).installedVersion(),
);

/// Looks for a new version when the app opens or comes back, and shows the
/// popup on Today only: never during a workout (owner, 2026-12-28).
class UpdatePrompt extends ConsumerStatefulWidget {
  const UpdatePrompt({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends ConsumerState<UpdatePrompt> {
  late final AppLifecycleListener _lifecycle;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!mounted || !ref.read(autoUpdateCheckProvider)) return;
    if (!_cleared) {
      _cleared = true;
      unawaited(ref.read(appUpdatesProvider).clearDownloads());
    }
    await _check();
  }

  /// Once per start: later an update may wait for the installer.
  static bool _cleared = false;

  bool get _onToday =>
      mounted &&
      GoRouter.of(context)
              .routerDelegate
              .currentConfiguration
              .last
              .matchedLocation ==
          Routes.today;

  Future<void> _check() async {
    if (_busy || !mounted || !ref.read(autoUpdateCheckProvider)) return;
    if (!_onToday) return;
    _busy = true;
    try {
      final release = await ref.read(appUpdatesProvider).checkQuietly();
      if (release == null || !mounted || !_onToday) return;
      await showUpdateDialog(context, release);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> showUpdateDialog(BuildContext context, AppRelease release) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UpdateDialog(release: release),
    );

enum _Step { offer, downloading, ready, failed }

class _UpdateDialog extends ConsumerStatefulWidget {
  const _UpdateDialog({required this.release});

  final AppRelease release;

  @override
  ConsumerState<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends ConsumerState<_UpdateDialog> {
  late AppRelease _release = widget.release;
  _Step _step = _Step.offer;
  double _progress = 0;
  File? _apk;
  DownloadCancel? _cancel;

  @override
  void dispose() {
    _cancel?.cancelled = true;
    super.dispose();
  }

  void _later() {
    unawaited(ref.read(appUpdatesProvider).remindLater(_release));
    Navigator.pop(context);
  }

  Future<void> _download() async {
    final cancel = _cancel = DownloadCancel();
    setState(() {
      _step = _Step.downloading;
      _progress = 0;
    });
    try {
      final apk = await ref
          .read(appUpdatesProvider)
          .download(
            _release,
            cancel: cancel,
            onProgress: (v) {
              // A repaint per percent is plenty.
              if (mounted && (v - _progress >= 0.01 || v >= 1)) {
                setState(() => _progress = v);
              }
            },
          );
      if (!mounted) return;
      setState(() {
        _apk = apk;
        _step = _Step.ready;
      });
      await _install();
    } on DownloadCancelled {
      if (mounted) setState(() => _step = _Step.offer);
    } on PatchFailed {
      // Offer the whole APK, with its real size.
      if (mounted) {
        setState(() {
          _release = _release.withoutPatch();
          _step = _Step.offer;
        });
      }
    } on Object catch (e) {
      debugPrint('Update failed: $e');
      if (mounted) setState(() => _step = _Step.failed);
    }
  }

  Future<void> _install() async {
    try {
      await ref.read(appUpdatesProvider).install(_apk!);
    } on Object catch (e) {
      debugPrint('Installer not opened: $e');
      if (mounted) setState(() => _step = _Step.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant);
    final release = _release;
    final mb = release.downloadBytes / 1e6;
    final size = '${mb < 10 ? mb.toStringAsFixed(1) : mb.round()} MB';

    return PopScope(
      // Back = "Later" on the offer; a download has its own Cancel.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step != _Step.downloading) _later();
      },
      child: AlertDialog(
        backgroundColor: AppColors.surfaceAlt,
        icon: const Icon(
          Icons.system_update_rounded,
          size: 40,
          color: AppColors.primary,
        ),
        title: Text(switch (_step) {
          _Step.offer => 'Update available',
          _Step.downloading => 'Downloading...',
          _Step.ready => 'Ready to install',
          _Step.failed => 'Update failed',
        }, textAlign: TextAlign.center),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: switch (_step) {
                _Step.offer => [
                  Center(
                    child: Text(
                      'Version ${release.version} · $size',
                      style: muted,
                    ),
                  ),
                  if (release.notes.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text("What's new", style: text.titleSmall),
                    const SizedBox(height: 6),
                    for (final line in release.notes.take(12))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(line, style: text.bodyMedium),
                      ),
                  ],
                ],
                _Step.downloading => [
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: _progress,
                      minHeight: 10,
                      color: AppColors.primary,
                      backgroundColor: AppColors.surfaceMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: Text(
                      '${(_progress * 100).floor()}% of $size',
                      style: muted,
                    ),
                  ),
                ],
                _Step.ready => [
                  Text(
                    'Android asks you to confirm. The first time, allow '
                    'installs from Gym-Tracker. Your workouts stay.',
                    style: muted,
                  ),
                ],
                _Step.failed => [
                  Text(
                    'Check your connection and try again. '
                    'Nothing was changed.',
                    style: muted,
                  ),
                ],
              },
            ),
          ),
        ),
        actions: [
          if (_step == _Step.downloading)
            TextButton(
              onPressed: () => _cancel?.cancelled = true,
              child: const Text('Cancel'),
            )
          else ...[
            TextButton(onPressed: _later, child: const Text('Later')),
            FilledButton(
              onPressed: _step == _Step.ready ? _install : _download,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 20),
              ),
              child: Text(switch (_step) {
                _Step.ready => 'Install',
                _Step.failed => 'Try again',
                _ => 'Update now',
              }),
            ),
          ],
        ],
      ),
    );
  }
}
