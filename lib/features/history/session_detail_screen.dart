import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/day_icon.dart';
import '../../app/widgets/load_error.dart';
import '../../app/widgets/motion.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';
import '../session/rest_bubble.dart';
import '../session/time_split_card.dart';

/// One session from the history (M4): every set per exercise, the treadmill
/// and what was skipped.
class SessionDetailScreen extends ConsumerWidget {
  const SessionDetailScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final catalog = ref.watch(catalogProvider).value;
    final sessionAsync = ref.watch(sessionByIdProvider(sessionId));
    final session = sessionAsync.value;
    final sets = ref.watch(sessionSetsProvider(sessionId)).value ?? const [];
    final cardio =
        ref.watch(sessionCardioProvider(sessionId)).value ?? const [];

    Widget body;
    if (sessionAsync.hasError && session == null) {
      body = const LoadError('Could not load this session.');
    } else if (catalog == null || (sessionAsync.isLoading && session == null)) {
      body = const Center(child: CircularProgressIndicator());
    } else if (session == null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'This session no longer exists (it may have been reset).',
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
      );
    } else {
      body = _Detail(
        catalog: catalog,
        entry: HistoryEntry(SessionReport(session, sets), cardio),
        sets: sets,
      );
    }

    return Scaffold(
      floatingActionButton: const RestBubble(),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.canPop()
                        ? context.pop()
                        : context.go(Routes.history),
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Text('Workout details', style: text.titleMedium),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({
    required this.catalog,
    required this.entry,
    required this.sets,
  });

  final Catalog catalog;
  final HistoryEntry entry;

  /// In the order they were done.
  final List<LoggedSet> sets;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final session = entry.session;
    final report = entry.report;
    final date = parseIsoDate(session.date);
    final title = session.title.isEmpty ? 'Workout' : session.title;

    // Exercises in the order they were started.
    final byExercise = <String, List<LoggedSet>>{};
    for (final s in sets) {
      (byExercise[s.exerciseCode] ??= []).add(s);
    }
    final skipped = [
      for (final code in session.skipped)
        if (!byExercise.containsKey(code)) ?catalog.exerciseByCode(code),
    ];
    final start = session.startedAt, end = session.finishedAt;
    final minutes = entry.durationMinutes;

    var i = 0;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        FadeSlideIn(
          index: i++,
          child: Row(
            children: [
              if (session.kind case final kind?) ...[
                DayIcon(kind: kind, size: 36),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  title,
                  style: text.displaySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              session.isFinished
                  ? const Tag.primary('DONE', icon: Icons.check)
                  : const Tag('UNFINISHED'),
            ],
          ),
        ),
        const SizedBox(height: 6),
        FadeSlideIn(
          index: i++,
          child: Text(
            [
              formatLongDate(date),
              if (start != null && end != null)
                '${formatTime(start)}–${formatTime(end)}'
              else if (start != null)
                'started ${formatTime(start)}',
            ].join(' · '),
            style: text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: 18),
        FadeSlideIn(
          index: i++,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                children: [
                  _Stat(value: '${report.exerciseCount}', label: 'exercises'),
                  _Stat(value: '${report.setCount}', label: 'sets'),
                  _Stat(
                    value: formatNumber(report.volumeKg.round()),
                    label: 'kg volume',
                  ),
                  _Stat(
                    value: minutes == null ? '–' : '$minutes',
                    label: 'minutes',
                  ),
                ],
              ),
            ),
          ),
        ),
        if (entry.time case final time?) ...[
          const SizedBox(height: 14),
          FadeSlideIn(index: i++, child: TimeSplitCard(time)),
        ],
        if (byExercise.isNotEmpty) ...[
          const SizedBox(height: 24),
          FadeSlideIn(
            index: i++,
            child: Text('Exercises', style: text.titleLarge),
          ),
          const SizedBox(height: 10),
          for (final MapEntry(key: code, value: list) in byExercise.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FadeSlideIn(
                index: i++,
                child: _ExerciseCard(
                  exercise: catalog.exerciseByCode(code),
                  code: code,
                  sets: list
                    ..sort((a, b) => a.setNumber.compareTo(b.setNumber)),
                ),
              ),
            ),
        ],
        if (entry.cardio.isNotEmpty) ...[
          const SizedBox(height: 14),
          FadeSlideIn(
            index: i++,
            child: Text('Treadmill', style: text.titleLarge),
          ),
          const SizedBox(height: 10),
          for (final c in entry.cardio)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FadeSlideIn(
                index: i++,
                child: _CardioCard(
                  entry: c,
                  exercise: catalog.exerciseByCode(c.exerciseCode),
                ),
              ),
            ),
        ],
        if (skipped.isNotEmpty) ...[
          const SizedBox(height: 14),
          FadeSlideIn(
            index: i++,
            child: Text(
              '${plural(skipped.length, 'exercise')} skipped',
              style: text.titleMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          FadeSlideIn(
            index: i++,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in skipped)
                  Chip(
                    avatar: const Icon(Icons.redo_rounded, size: 16),
                    label: Text('${e.code} · ${e.name}'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
        ],
        if (byExercise.isEmpty && entry.cardio.isEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'No sets were logged in this session.',
            style: text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: text.headlineSmall?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: text.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({
    required this.exercise,
    required this.code,
    required this.sets,
  });

  final Exercise? exercise;
  final String code;

  /// By set number.
  final List<LoggedSet> sets;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final volume = sets.fold(0.0, (sum, s) => sum + s.volumeKg);
    // Top set: the last set heavier than all the others (spec 6, M3).
    final last = sets.length > 1 ? sets.last : null;
    final topSet =
        last != null &&
        (last.weightKg ?? 0) >
            sets
                .take(sets.length - 1)
                .map((s) => s.weightKg ?? 0)
                .fold(0.0, (a, b) => a > b ? a : b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: exercise == null
                      ? null
                      : SvgPicture.asset(exercise!.illustrationAsset),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        code,
                        style: text.labelSmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        exercise?.name ?? code,
                        style: text.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${formatNumber(volume.round())} kg',
                  style: text.titleSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final s in sets)
              _SetRow(set: s, isTopSet: topSet && identical(s, last)),
          ],
        ),
      ),
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({required this.set, required this.isTopSet});

  final LoggedSet set;
  final bool isTopSet;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final weight = set.weightKg;
    final reps = set.reps;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isTopSet
            ? AppColors.primary.withValues(alpha: 0.12)
            : AppColors.surfaceMuted.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: isTopSet
            ? Border.all(color: AppColors.primary.withValues(alpha: 0.5))
            : null,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              'SET ${set.setNumber}',
              style: text.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              [
                weight == null ? '–' : formatKg(weight),
                if (reps != null) '× $reps',
              ].join(' '),
              style: text.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (isTopSet) ...[
            const Tag.primary('TOP SET'),
            const SizedBox(width: 8),
          ],
          if (set.rir case final rir?)
            Text(
              'RIR ${rir >= 4 ? '4+' : rir}',
              style: text.labelMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _CardioCard extends StatelessWidget {
  const _CardioCard({required this.entry, required this.exercise});

  final CardioEntry entry;
  final Exercise? exercise;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final distance = entry.distanceOrEstimateKm;
    final parts = [
      '${entry.minutes} min',
      if (entry.incline case final i?) 'incline ${formatNumber(i)}',
      if (entry.speedKmh case final s?) '${formatNumber(s)} km/h',
      if (distance != null)
        '${entry.distanceKm == null ? '≈ ' : ''}'
            '${formatNumber(distance, maxDecimals: 1)} km',
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(14),
              ),
              child: exercise == null
                  ? null
                  : SvgPicture.asset(exercise!.illustrationAsset),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    exercise?.name ?? entry.exerciseCode,
                    style: text.titleMedium,
                  ),
                  Text(
                    parts.join(' · '),
                    style: text.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
