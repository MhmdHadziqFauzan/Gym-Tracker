import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/number_dialog.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';
import '../../src/rust/api/model.dart' as core;
import '../session/rest_access_sheet.dart';
import '../session/rest_bubble.dart';
import '../session/rest_timer.dart';
import '../session/session_logic.dart';
import '../update/update_prompt.dart';

/// Settings (spec 7.7): goals, rest, reminder, program, weights, backup and
/// account. Every change is saved at once.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  void _save(Map<String, Object?> changes) {
    final uid = ref.read(uidProvider);
    if (uid != null) {
      ref.read(userRepositoryProvider).saveSettings(uid, changes);
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(userSettingsProvider).value;
    final catalog = ref.watch(catalogProvider).value;
    final days = ref.watch(programProvider).value?.days ?? const [];
    final user = ref.watch(authStateProvider).value;
    if (settings == null || catalog == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final version = ref.watch(installedVersionProvider).value;
    final rest = settings.restSeconds;
    final custom = rest != null && !UserSettings.restChoices.contains(rest);
    final reminder = settings.reminder;
    final today = ref.watch(clockProvider)();
    final cycle = settings.cycleStartDate;
    final machines = [
      for (final e in catalog.equipment)
        if (e.defaultIncrementKg != null) e,
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      floatingActionButton: const RestBubble(),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _Group('Goals', [
            _Row(
              'Workouts per week',
              subtitle:
                  'A shorter week pauses your streak, it never breaks it.',
              value: '${settings.weeklyGoal}',
              onTap: () => _pickNumber(
                'Workouts per week',
                settings.weeklyGoal.toDouble(),
                'weeklyGoal',
                1,
                7,
              ),
            ),
            _Row(
              'Protein per day',
              value: '${settings.proteinGoalG} g',
              onTap: () => _pickNumber(
                'Protein per day (g)',
                settings.proteinGoalG.toDouble(),
                'proteinGoalG',
                10,
                400,
              ),
            ),
            _Row(
              'Water per day',
              value: '${formatNumber(settings.waterGoalMl)} ml',
              onTap: () => _pickNumber(
                'Water per day (ml)',
                settings.waterGoalMl.toDouble(),
                'waterGoalMl',
                250,
                8000,
              ),
            ),
          ]),
          _Group('Workout', [
            _Block(
              'Rest time',
              hint: rest == null
                  ? 'Follow program: compound 120 s, isolation 60 s, core 45 s.'
                  : 'Every exercise uses $rest seconds.',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in UserSettings.restChoices)
                    ChoiceChip(
                      label: Text('$s s'),
                      selected: rest == s,
                      onSelected: (_) => _save({'restSeconds': s}),
                    ),
                  ChoiceChip(
                    label: Text(custom ? 'Custom · $rest s' : 'Custom'),
                    selected: custom,
                    onSelected: (_) => _pickNumber(
                      'Rest between sets (seconds)',
                      (rest ?? 90).toDouble(),
                      'restSeconds',
                      UserSettings.minRestSeconds.toDouble(),
                      UserSettings.maxRestSeconds.toDouble(),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('Follow program'),
                    selected: rest == null,
                    onSelected: (_) => _save({'restSeconds': null}),
                  ),
                ],
              ),
            ),
            _Row(
              'Rest alert over other apps',
              subtitle: 'Permissions and a quick test',
              onTap: () => showRestAccessSheet(context),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Keep screen on'),
              subtitle: const Text('While a workout is open'),
              value: settings.keepScreenOn,
              onChanged: (v) => _save({'keepScreenOn': v}),
            ),
            _Block(
              'Gym reminder',
              hint: reminder == null || reminder.weekdays.isEmpty
                  ? 'Pick the days you want a nudge.'
                  : 'At ${_clock(reminder)} on these days.',
              trailing: TextButton(
                onPressed: () => _pickTime(reminder),
                child: Text(_clock(reminder)),
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      showCheckmark: false,
                      label: Text(weekdayShort(d)),
                      selected: reminder?.weekdays.contains(d) ?? false,
                      onSelected: (on) => _saveReminder(
                        reminder,
                        weekdays: {
                          for (final x in reminder?.weekdays ?? const <int>{})
                            if (x != d) x,
                          if (on) d,
                        },
                      ),
                    ),
                ],
              ),
            ),
          ]),
          _Group('Program', [
            for (final d in days)
              if (d.exercises.isNotEmpty)
                _Row(
                  d.title,
                  subtitle:
                      '${plural(d.exercises.length, 'exercise')}'
                      '${d.treadmill == null ? '' : ' · treadmill ${d.treadmill!.minutes} min'}',
                  onTap: () => context.push(Routes.editDay(d.dayId)),
                ),
            _Row(
              'Deload cycle',
              subtitle: cycle == null
                  ? 'Every 6th week is lighter.'
                  : 'Started ${formatLongDate(parseIsoDate(cycle))}. '
                        'Every 6th week is lighter.',
              value: 'Week ${weekInCycle(settings, today)}',
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: cycle == null ? today : parseIsoDate(cycle),
                  firstDate: DateTime(today.year - 2),
                  lastDate: DateTime(today.year + 1),
                  helpText: 'First day of the 6-week cycle',
                );
                if (picked != null) {
                  _save({'cycleStartDate': formatIsoDate(picked)});
                }
              },
            ),
          ]),
          _Group('Weights', [
            _Block(
              'Dumbbells',
              hint: 'Tap one to remove it.',
              child: _WeightChips(
                values: settings.dumbbellWeightsKg,
                onChanged: (v) => _save({'dumbbellWeightsKg': v}),
              ),
            ),
            _Block(
              'Plates',
              hint: 'Used for the plates-per-side hint.',
              child: _WeightChips(
                values: settings.plateSizesKg,
                onChanged: (v) => _save({'plateSizesKg': v}),
              ),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              title: const Text('Weight step per machine'),
              children: [
                for (final e in machines)
                  _Row(
                    e.name,
                    value: formatKg(_step(settings, e)),
                    onTap: () async {
                      final v = await showNumberDialog(
                        context,
                        title: 'Step for ${e.name}',
                        initial: _step(settings, e),
                        suffix: 'kg',
                        min: 0.25,
                        max: 50,
                      );
                      if (v != null) _save({'incrementOverrides.${e.id}': v});
                    },
                  ),
              ],
            ),
          ]),
          _Group('Your data', [
            _Row(
              'Export backup',
              subtitle: 'One JSON file with everything you logged',
              icon: Icons.ios_share_rounded,
              onTap: _busy ? null : _export,
            ),
            _Row(
              'Import backup',
              subtitle: 'Checked first; asks before writing',
              icon: Icons.download_rounded,
              onTap: _busy ? null : _import,
            ),
          ]),
          _Group('App', [
            _Row(
              'Check for updates',
              subtitle: version == null ? null : 'Version $version',
              icon: Icons.system_update_rounded,
              onTap: _busy ? null : _checkUpdate,
            ),
            _Row(
              'Welcome pages',
              subtitle: 'What the app can do, in three pages',
              icon: Icons.waving_hand_rounded,
              onTap: () => context.push(Routes.welcome),
            ),
          ]),
          _Group('Account', [
            _Row(
              user?.displayName?.isNotEmpty ?? false
                  ? user!.displayName!
                  : 'Account',
              subtitle: user?.isAnonymous ?? false
                  ? 'Test account: signing out loses access to its data.'
                  : 'Synced with your Google account',
              icon: Icons.person_outline_rounded,
            ),
            _Row(
              'Sign out',
              icon: Icons.logout_rounded,
              danger: true,
              onTap: () => confirmSignOut(context, ref),
            ),
            _Row(
              'Licenses',
              icon: Icons.description_outlined,
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Gym-Tracker',
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Future<void> _checkUpdate() async {
    setState(() => _busy = true);
    try {
      final release = await ref.read(appUpdatesProvider).check();
      if (!mounted) return;
      release == null
          ? _say('You have the latest version.')
          : await showUpdateDialog(context, release);
    } on Object {
      if (mounted) _say('Could not check for updates. Are you online?');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static double _step(UserSettings s, Equipment e) =>
      s.incrementOverrides[e.id] ?? e.defaultIncrementKg!;

  static String _clock(GymReminder? r) =>
      formatTime(DateTime(2000, 1, 1, r?.hour ?? 17, r?.minute ?? 0));

  Future<void> _pickNumber(
    String title,
    double initial,
    String key,
    double min,
    double max,
  ) async {
    final v = await showNumberDialog(
      context,
      title: title,
      initial: initial,
      helper: '${formatNumber(min)} to ${formatNumber(max)}',
      min: min,
      max: max,
    );
    if (v != null) _save({key: v.round()});
  }

  void _saveReminder(GymReminder? old, {Set<int>? weekdays, TimeOfDay? time}) {
    final next = GymReminder(
      weekdays: weekdays ?? old?.weekdays ?? const {},
      hour: time?.hour ?? old?.hour ?? 17,
      minute: time?.minute ?? old?.minute ?? 0,
    );
    _save({'reminder': next.toJson()});
    ref.read(restAlertsProvider).setReminder(next);
  }

  Future<void> _pickTime(GymReminder? reminder) async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: reminder?.hour ?? 17,
        minute: reminder?.minute ?? 0,
      ),
    );
    if (time != null) _saveReminder(reminder, time: time);
  }

  Future<void> _export() async {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    setState(() => _busy = true);
    try {
      final now = ref.read(clockProvider)();
      final text = await ref.read(backupRepositoryProvider).export(uid, now);
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/gym-tracker-backup-${formatIsoDate(now)}.json',
      );
      await file.writeAsString(text);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: 'application/json')]),
      );
    } on Object catch (e) {
      if (mounted) _say('Export failed: ${backupErrorText(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    final repo = ref.read(backupRepositoryProvider);
    setState(() => _busy = true);
    try {
      final path = (await FilePicker.pickFiles()).firstOrNull?.path;
      if (path == null) return;
      final (summary, checked) = await repo.check(
        await File(path).readAsString(),
      );
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.surfaceAlt,
          title: const Text('Import this backup?'),
          content: Text(
            '${plural(summary.sessionCount, 'workout')}, '
            '${plural(summary.setCount, 'set')}, '
            '${plural(summary.cardioCount, 'treadmill entry', 'treadmill entries')} and '
            '${plural(summary.bodyWeightCount, 'weigh-in')}.\n\n'
            'Your program and settings are replaced, and days that exist in '
            'both are overwritten. Other days stay.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Import'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      repo.import(uid, checked);
      _say('Backup imported');
    } on Object catch (e) {
      if (mounted) _say('Import failed: ${backupErrorText(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

/// What went wrong with a backup file, in plain words.
String backupErrorText(Object error) => switch (error) {
  core.BackupError_InvalidJson() ||
  FormatException() => 'this file is not readable JSON.',
  core.BackupError_WrongFormat() => 'this is not a Gym-Tracker backup.',
  core.BackupError_UnsupportedVersion(:final version) =>
    'it was made by a newer app version (format $version).',
  core.BackupError_InvalidField(:final path, :final message) =>
    '$path $message.',
  _ => '$error',
};

/// Asks first; a test account would be lost for good.
Future<void> confirmSignOut(BuildContext context, WidgetRef ref) async {
  final anonymous = ref.read(authStateProvider).value?.isAnonymous ?? false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.surfaceAlt,
      title: const Text('Sign out?'),
      content: Text(
        anonymous
            ? 'This is a test account without a password. After signing out '
                  'its data cannot be opened again. Export a backup first.'
            : 'Your data stays in your account. Sign in again to see it.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          child: const Text('Sign out'),
        ),
      ],
    ),
  );
  if (ok == true) await ref.read(authRepositoryProvider).signOut();
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(children: children),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(
    this.title, {
    this.subtitle,
    this.value,
    this.icon,
    this.onTap,
    this.danger = false,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: icon == null
        ? null
        : Icon(icon, color: danger ? AppColors.error : null),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: value != null
        ? Text(value!, style: Theme.of(context).textTheme.titleMedium)
        : onTap == null || icon != null
        ? null
        : const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

class _Block extends StatelessWidget {
  const _Block(this.title, {required this.child, this.hint, this.trailing});

  final String title;
  final String? hint;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: text.bodyLarge)),
              ?trailing,
            ],
          ),
          const SizedBox(height: 8),
          child,
          if (hint != null) ...[
            const SizedBox(height: 8),
            Text(
              hint!,
              style: text.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeightChips extends StatelessWidget {
  const _WeightChips({required this.values, required this.onChanged});

  final List<double> values;
  final ValueChanged<List<double>> onChanged;

  @override
  Widget build(BuildContext context) {
    final sorted = [...values]..sort();
    return AnimatedSize(
      duration: Motion.normal,
      curve: Motion.curve,
      alignment: Alignment.topLeft,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final v in sorted)
            Pressable(
              semanticLabel: 'Remove ${formatKg(v)}',
              // The list never gets empty: it drives the next weight.
              onTap: sorted.length == 1
                  ? null
                  : () => onChanged([
                      for (final x in sorted)
                        if (x != v) x,
                    ]),
              child: Tag(formatNumber(v)),
            ),
          Pressable(
            semanticLabel: 'Add weight',
            onTap: () async {
              final v = await showNumberDialog(
                context,
                title: 'Add weight (kg)',
                initial: sorted.isEmpty ? 5 : sorted.last,
                suffix: 'kg',
                min: 0.25,
                max: 200,
              );
              if (v != null && !sorted.contains(v)) {
                onChanged([...sorted, v]..sort());
              }
            },
            child: const Tag.primary('ADD', icon: Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}
