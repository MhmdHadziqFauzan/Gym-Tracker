import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home_shell.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../app/widgets/load_error.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/number_dialog.dart';
import '../../app/widgets/stepper.dart';
import '../../domain/body_weight.dart';
import '../../domain/format.dart';
import '../../src/rust/api/model.dart' as core;
import 'weight_chart.dart';

/// Weight (spec 7.6, M4; named in English at the owner's request,
/// 2026-12-24): the chart, the trend from Rust, one quick number per day
/// (today or another date, e.g. the Saturday weigh-in) and the entries,
/// which can be corrected or deleted.
class BodyWeightScreen extends ConsumerStatefulWidget {
  const BodyWeightScreen({super.key});

  @override
  ConsumerState<BodyWeightScreen> createState() => _BodyWeightScreenState();
}

class _BodyWeightScreenState extends ConsumerState<BodyWeightScreen> {
  /// What the stepper shows; `null` until the user touches it.
  double? _draft;

  /// Weights are limited to what a person can weigh.
  static const _min = 20.0, _max = 300.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final async = ref.watch(bodyWeightProvider);
    final entries = async.value ?? const <BodyWeightEntry>[];
    final trend = ref.watch(weightTrendProvider);
    final todayDate = ref.watch(clockProvider)();
    final today = formatIsoDate(todayDate);
    final saved = entries.where((e) => e.date == today).firstOrNull;
    final value =
        _draft ?? saved?.weightKg ?? entries.firstOrNull?.weightKg ?? 70.0;
    final changed = saved == null || saved.weightKg != value;

    var i = 0;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: async.hasError && entries.isEmpty
            ? const LoadError('Could not load your weigh-ins.')
            : async.isLoading && entries.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  16,
                  20,
                  HomeShell.bottomInset(context),
                ),
                children: [
                  FadeSlideIn(
                    index: i++,
                    child: Text('Weight', style: text.headlineMedium),
                  ),
                  const SizedBox(height: 4),
                  FadeSlideIn(
                    index: i++,
                    child: Text(
                      'Weigh in on the same day and time, e.g. Saturday morning '
                      'before breakfast.',
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (entries.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    FadeSlideIn(
                      index: i++,
                      child: _ChartCard(entries: entries),
                    ),
                  ],
                  if (trend.latest != null) ...[
                    const SizedBox(height: 12),
                    FadeSlideIn(
                      index: i++,
                      child: _TrendRow(trend: trend),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FadeSlideIn(
                    index: i++,
                    child: _InputCard(
                      date: todayDate,
                      value: value,
                      saved: saved != null,
                      changed: changed,
                      onChanged: (v) => setState(
                        () => _draft = BodyWeightEntry.round(
                          v.clamp(_min, _max).toDouble(),
                        ),
                      ),
                      onType: () async {
                        final typed = await showNumberDialog(
                          context,
                          title: 'Body weight (kg)',
                          initial: value,
                          suffix: 'kg',
                          min: _min,
                          max: _max,
                        );
                        if (typed != null) {
                          setState(() => _draft = BodyWeightEntry.round(typed));
                        }
                      },
                      onSave: () => _save(today, value),
                    ),
                  ),
                  const SizedBox(height: 24),
                  FadeSlideIn(
                    index: i++,
                    child: Row(
                      children: [
                        Expanded(child: Text('Log', style: text.titleLarge)),
                        TextButton.icon(
                          onPressed: () => _addOtherDate(entries),
                          icon: const Icon(Icons.event_rounded),
                          label: const Text('Other date'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (entries.isEmpty)
                    FadeSlideIn(
                      index: i++,
                      child: Text(
                        'No weigh-ins yet. Save today\'s weight, or log '
                        'an earlier one with "Other date".',
                        style: text.bodyMedium?.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    FadeSlideIn(
                      index: i++,
                      child: Card(
                        child: Column(
                          children: [
                            for (final (n, e) in entries.take(60).indexed) ...[
                              if (n > 0)
                                const Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                ),
                              _EntryRow(
                                entry: e,
                                previous: n + 1 < entries.length
                                    ? entries[n + 1]
                                    : null,
                                isToday: e.date == today,
                                onTap: () => _edit(e),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  void _save(String date, double kg) {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    ref.read(bodyWeightRepositoryProvider).save(uid, date, kg);
    HapticFeedback.mediumImpact();
    setState(() => _draft = null);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${formatKg(kg)} saved')));
  }

  /// A weigh-in on another day (e.g. last Saturday). A date that already has
  /// an entry opens that entry.
  Future<void> _addOtherDate(List<BodyWeightEntry> entries) async {
    final today = ref.read(clockProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: today.subtract(const Duration(days: 1)),
      firstDate: DateTime(today.year - 5),
      lastDate: today,
      helpText: 'Weigh-in date',
      cancelText: 'Cancel',
      confirmText: 'Select',
    );
    if (picked == null || !mounted) return;
    final date = formatIsoDate(picked);
    final existing = entries.where((e) => e.date == date).firstOrNull;
    if (existing != null) return _edit(existing);
    // Start from the weigh-in closest in time.
    int distance(BodyWeightEntry e) =>
        parseIsoDate(e.date).difference(picked).inDays.abs();
    final near = [...entries]
      ..sort((a, b) => distance(a).compareTo(distance(b)));
    await _edit(
      BodyWeightEntry(date: date, weightKg: near.firstOrNull?.weightKg ?? 70),
      isNew: true,
    );
  }

  /// Correct or delete an entry, or save a new one ([isNew]).
  Future<void> _edit(BodyWeightEntry entry, {bool isNew = false}) async {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    final result = await showModalBottomSheet<_EditResult>(
      context: context,
      useRootNavigator: true, // over the tab bar, not under it
      backgroundColor: AppColors.surfaceAlt,
      showDragHandle: true,
      builder: (context) =>
          _EditSheet(entry: entry, isNew: isNew, min: _min, max: _max),
    );
    if (result == null || !mounted) return;
    final repo = ref.read(bodyWeightRepositoryProvider);
    if (result.delete) {
      repo.delete(uid, entry.date);
    } else {
      repo.save(uid, entry.date, result.weightKg);
      if (isNew) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                '${formatKg(result.weightKg)} saved for '
                '${formatShortDate(parseIsoDate(entry.date))}',
              ),
            ),
          );
      }
    }
    if (entry.date == formatIsoDate(ref.read(clockProvider)())) {
      setState(() => _draft = null);
    }
    HapticFeedback.selectionClick();
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.entries});

  /// Newest first.
  final List<BodyWeightEntry> entries;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final first = parseIsoDate(entries.last.date);
    final sameYear = first.year == parseIsoDate(entries.first.date).year;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Weight trend', style: text.titleMedium),
            Text(
              '${plural(entries.length, 'weigh-in')} · since ${formatDayMonth(first)}'
              '${sameYear ? '' : ', ${first.year}'}',
              style: text.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            WeightChart(entries: entries),
          ],
        ),
      ),
    );
  }
}

class _InputCard extends StatelessWidget {
  const _InputCard({
    required this.date,
    required this.value,
    required this.saved,
    required this.changed,
    required this.onChanged,
    required this.onType,
    required this.onSave,
  });

  final DateTime date;
  final double value;
  final bool saved;
  final bool changed;
  final ValueChanged<double> onChanged;
  final VoidCallback onType;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF20251A), AppColors.surfaceAlt],
        ),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'TODAY · ${formatDayMonth(date)}',
                  style: text.labelMedium?.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              if (saved)
                const Tag.primary('SAVED', icon: Icons.check)
              else
                const Tag('NOT LOGGED'),
            ],
          ),
          const SizedBox(height: 16),
          ValueStepper(
            value: formatNumber(value, maxDecimals: 1),
            unit: 'kg',
            semanticLabel: 'body weight',
            onMinus: () => onChanged(value - BodyWeightEntry.step),
            onPlus: () => onChanged(value + BodyWeightEntry.step),
            onTapValue: onType,
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              'Tap the number to type',
              style: text.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: changed ? onSave : null,
              icon: Icon(
                saved && changed ? Icons.sync_rounded : Icons.check_rounded,
                size: 24,
              ),
              label: Text(
                !changed
                    ? 'Saved'
                    : saved
                    ? 'Update'
                    : 'Save',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendRow extends StatelessWidget {
  const _TrendRow({required this.trend});

  final core.WeightTrend trend;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final average = trend.average7DKg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _TrendTile(
                label: 'Since last',
                value: trend.changeFromPreviousKg,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _TrendTile(label: '7 days', value: trend.change7DKg),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _TrendTile(
                label: 'Since start',
                value: trend.changeTotalKg,
              ),
            ),
          ],
        ),
        if (average != null) ...[
          const SizedBox(height: 10),
          Text(
            '7-day average: ${formatNumber(average, maxDecimals: 1)} kg'
            '${trend.minKg != null && trend.minKg != trend.maxKg ? ' · range ${formatNumber(trend.minKg!, maxDecimals: 1)}–${formatNumber(trend.maxKg!, maxDecimals: 1)} kg' : ''}',
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

/// A change in kg. Up and down are shown neutrally: whether a change is good
/// depends on the goal, and the app gives no advice (spec 8.2).
class _TrendTile extends StatelessWidget {
  const _TrendTile({required this.label, required this.value});

  final String label;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final v = value;
    final icon = v == null || (v * 10).round() == 0
        ? Icons.trending_flat_rounded
        : v > 0
        ? Icons.trending_up_rounded
        : Icons.trending_down_rounded;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                v == null ? '–' : '${formatSignedKg(v)} kg',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.previous,
    required this.isToday,
    required this.onTap,
  });

  final BodyWeightEntry entry;
  final BodyWeightEntry? previous;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final prev = previous;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                isToday ? 'Today' : formatShortDate(parseIsoDate(entry.date)),
                style: text.bodyLarge,
              ),
            ),
            if (prev != null)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Text(
                  formatSignedKg(entry.weightKg - prev.weightKg),
                  style: text.bodyMedium?.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            Text(
              formatKg(entry.weightKg),
              style: text.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _EditResult {
  const _EditResult.save(this.weightKg) : delete = false;
  const _EditResult.delete() : weightKg = 0, delete = true;

  final double weightKg;
  final bool delete;
}

class _EditSheet extends StatefulWidget {
  const _EditSheet({
    required this.entry,
    required this.min,
    required this.max,
    this.isNew = false,
  });

  final BodyWeightEntry entry;
  final double min, max;

  /// A date without an entry yet: "Simpan", nothing to delete.
  final bool isNew;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late double _value = widget.entry.weightKg;

  void _set(double v) => setState(
    () => _value = BodyWeightEntry.round(
      v.clamp(widget.min, widget.max).toDouble(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              formatLongDate(parseIsoDate(widget.entry.date)),
              style: text.titleLarge,
            ),
            const SizedBox(height: 16),
            ValueStepper(
              value: formatNumber(_value, maxDecimals: 1),
              unit: 'kg',
              semanticLabel: 'body weight',
              onMinus: () => _set(_value - BodyWeightEntry.step),
              onPlus: () => _set(_value + BodyWeightEntry.step),
              onTapValue: () async {
                final typed = await showNumberDialog(
                  context,
                  title: 'Body weight (kg)',
                  initial: _value,
                  suffix: 'kg',
                  min: widget.min,
                  max: widget.max,
                );
                if (typed != null) _set(typed);
              },
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: !widget.isNew && _value == widget.entry.weightKg
                  ? null
                  : () => Navigator.pop(context, _EditResult.save(_value)),
              child: Text(widget.isNew ? 'Save' : 'Save changes'),
            ),
            if (!widget.isNew) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () =>
                    Navigator.pop(context, const _EditResult.delete()),
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Delete this weigh-in'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
