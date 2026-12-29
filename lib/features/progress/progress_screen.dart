import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home_shell.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/body_map.dart';
import '../../app/widgets/load_error.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/rolling_number.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';
import '../../src/rust/api/model.dart' as core;
import '../exercise/exercise_detail_screen.dart';
import 'progress_charts.dart';

/// Progress (spec 7.4, M5): streak, muscle map, weekly volume, strength per
/// exercise, records, training days and badges. Every number comes from Rust.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final setsAsync = ref.watch(yearSetsProvider);
    final sessionsAsync = ref.watch(allSessionsProvider);
    final catalog = ref.watch(catalogProvider).value;
    final sets = setsAsync.value;

    final Widget body;
    if ((setsAsync.hasError && sets == null) ||
        (sessionsAsync.hasError && sessionsAsync.value == null)) {
      body = const LoadError('Could not load your progress.');
    } else if (sets == null || sessionsAsync.value == null || catalog == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final trained = ref.watch(trainedSessionsProvider);
      final weeks = ref.watch(weeksProvider).value ?? const [];
      final records = ref.watch(recordsProvider).value ?? const [];
      final badges = ref.watch(badgesProvider).value ?? const [];
      final perDay = <String, int>{for (final s in trained) s.date: 0};
      for (final s in sets) {
        perDay[s.date] = (perDay[s.date] ?? 0) + 1;
      }
      final sections = [
        Text('Progress', style: text.headlineMedium),
        _StreakCard(ref.watch(consistencyProvider)),
        MuscleCard(ref.watch(muscleReportProvider), catalog: catalog),
        if (sets.isEmpty)
          _Section(
            title: 'Charts',
            child: Text(
              'Finish your first workout and your weekly volume, strength '
              'curves and records start here.',
              style: text.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
        if (weeks.isNotEmpty && sets.isNotEmpty)
          _Section(
            title: 'Weekly volume',
            child: WeekBars(weeks: weeks),
          ),
        if (sets.isNotEmpty) _StrengthSection(sets: sets, catalog: catalog),
        if (records.isNotEmpty)
          _RecordsSection(records: records, catalog: catalog),
        _Section(
          title: 'Training days',
          child: DayGrid(today: ref.watch(clockProvider)(), setsPerDay: perDay),
        ),
        if (badges.isNotEmpty) _BadgeSection(badges),
      ];
      body = ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          HomeShell.bottomInset(context),
        ),
        children: [
          for (final (i, s) in sections.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: FadeSlideIn(index: i, child: s),
            ),
        ],
      );
    }
    return Scaffold(body: SafeArea(bottom: false, child: body));
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.trailing});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            // The control moves below the title when text is large.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                ?trailing,
              ],
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    ),
  );
}

class _StreakCard extends StatelessWidget {
  const _StreakCard(this.data);

  final core.Consistency data;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A3312), AppColors.surfaceAlt],
        ),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        CountUp(
                          data.streakWeeks.toDouble(),
                          format: (v) => '${v.round()}',
                          style: text.displayMedium?.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${data.streakWeeks == 1 ? 'week' : 'weeks'} in a row',
                            style: text.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    Text('Next goal: ${data.milestoneLabel}', style: muted),
                    if (data.bestStreakWeeks > data.streakWeeks)
                      Text('Your best: ${data.bestStreakWeeks}', style: muted),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ProgressRing(
                value: data.streakWeeks / data.milestoneWeeks,
                size: 84,
                stroke: 9,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${data.streakWeeks}/${data.milestoneWeeks}',
                      style: text.titleLarge,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // This week, one step per workout of the weekly goal.
          Semantics(
            label: 'This week: ${data.thisWeek} of ${data.weeklyGoal} workouts',
            child: Row(
              children: [
                for (var i = 0; i < data.weeklyGoal; i++)
                  Expanded(
                    child: AnimatedContainer(
                      duration: Motion.slow,
                      height: 6,
                      margin: EdgeInsets.only(left: i == 0 ? 0 : 5),
                      decoration: BoxDecoration(
                        color: i < data.thisWeek
                            ? AppColors.primary
                            : AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'This week ${data.thisWeek}/${data.weeklyGoal}. ${data.message}',
              style: text.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The body map: recovery now, or sets of the last 7 days.
class MuscleCard extends StatefulWidget {
  const MuscleCard(this.loads, {super.key, required this.catalog});

  final List<core.MuscleLoad> loads;
  final Catalog catalog;

  @override
  State<MuscleCard> createState() => _MuscleCardState();
}

class _MuscleCardState extends State<MuscleCard> {
  bool _recovery = true;
  core.Muscle? _selected;

  /// Weekly sets that light a muscle up fully.
  static const _fullSets = 12.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant);
    final by = {for (final l in widget.loads) l.muscle: l};
    Color? colorOf(core.Muscle m) {
      final l = by[m];
      if (l == null) return null;
      if (_recovery) {
        return l.daysSince == null ? null : RecoveryColors.of(l.recovery);
      }
      if (l.sets7D == 0) return null;
      return Color.lerp(
        AppColors.chart[3],
        AppColors.chart[0],
        (l.sets7D / _fullSets).clamp(0, 1),
      );
    }

    final picked = by[_selected];
    return _Section(
      title: 'Your muscles',
      trailing: SegmentedButton<bool>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: const [
          ButtonSegment(value: true, label: Text('Recovery')),
          ButtonSegment(value: false, label: Text('7 days')),
        ],
        selected: {_recovery},
        onSelectionChanged: (v) => setState(() => _recovery = v.first),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BodyMap(
            key: ValueKey(_recovery),
            colorOf: colorOf,
            selected: _selected,
            onSelect: (m) => setState(() => _selected = m),
            pulsing: {
              if (_recovery)
                for (final l in widget.loads)
                  if (l.state == core.MuscleState.tired) l.muscle,
            },
            semanticLabel: _recovery
                ? 'Muscle recovery map'
                : 'Sets per muscle in the last 7 days',
          ),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: Motion.normal,
            child: picked == null
                ? Row(
                    key: ValueKey(_recovery),
                    children: [
                      Text(_recovery ? 'Just trained' : '1 set', style: muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          height: 8,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            gradient: LinearGradient(
                              colors: _recovery
                                  ? const [
                                      RecoveryColors.tired,
                                      RecoveryColors.recovering,
                                      RecoveryColors.fresh,
                                    ]
                                  : [AppColors.chart[3], AppColors.chart[0]],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(_recovery ? 'Rested' : '12+ sets', style: muted),
                    ],
                  )
                : _MuscleFacts(
                    picked,
                    key: ValueKey(picked.muscle),
                    exercises: [
                      for (final e in widget.catalog.exercises)
                        if (e.kind != ExerciseKind.cardio &&
                            e.primary.contains(picked.muscle))
                          e,
                    ],
                  ),
          ),
          if (picked == null) ...[
            const SizedBox(height: 8),
            Text(
              _recovery
                  ? 'Tap a muscle for details. An estimate from the sets you '
                        'logged; how you feel comes first.'
                  : 'Tap a muscle for details. Helping muscles count half.',
              style: muted,
            ),
          ],
        ],
      ),
    );
  }
}

class _MuscleFacts extends StatelessWidget {
  const _MuscleFacts(this.load, {super.key, required this.exercises});

  final core.MuscleLoad load;
  final List<Exercise> exercises;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final state = switch (load.state) {
      core.MuscleState.fresh => 'Rested',
      core.MuscleState.recovering => 'Recovering',
      core.MuscleState.tired => 'Just trained',
    };
    final last = switch (load.daysSince) {
      null => 'not trained in the last weeks',
      0 => 'trained today',
      1 => 'trained yesterday',
      final d => 'trained $d days ago',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(muscleName(load.muscle), style: text.titleLarge),
            ),
            Text('${(load.recovery * 100).round()}%', style: text.titleLarge),
          ],
        ),
        Text(
          '$state · $last · ${formatNumber(load.sets7D, maxDecimals: 1)} '
          'sets in 7 days',
          style: text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final e in exercises)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    label: Text(e.name),
                    onPressed: () => context.push(Routes.exercise(e.code)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Strength curve of one exercise; the ones trained most come first.
class _StrengthSection extends ConsumerStatefulWidget {
  const _StrengthSection({required this.sets, required this.catalog});

  final List<LoggedSet> sets;
  final Catalog catalog;

  @override
  ConsumerState<_StrengthSection> createState() => _StrengthSectionState();
}

class _StrengthSectionState extends ConsumerState<_StrengthSection> {
  String? _code;

  @override
  Widget build(BuildContext context) {
    final days = <String, Set<String>>{};
    for (final s in widget.sets) {
      (days[s.exerciseCode] ??= {}).add(s.date);
    }
    final codes = days.keys.toList()
      ..sort((a, b) {
        final n = days[b]!.length.compareTo(days[a]!.length);
        return n != 0 ? n : a.compareTo(b);
      });
    final code = days.containsKey(_code) ? _code! : codes.first;
    final stats = ref.watch(exerciseStatsProvider(code)).value;
    String name(String c) => widget.catalog.exerciseByCode(c)?.name ?? c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final c in codes.take(12))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(name(c)),
                    selected: c == code,
                    onSelected: (_) => setState(() => _code = c),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (stats != null && stats.points.isNotEmpty)
          Pressable(
            onTap: () => context.push(Routes.exercise(code)),
            child: StrengthCard(
              key: ValueKey(code),
              name: name(code),
              stats: stats,
            ),
          ),
      ],
    );
  }
}

class _RecordsSection extends StatelessWidget {
  const _RecordsSection({required this.records, required this.catalog});

  final List<core.PersonalRecord> records;
  final Catalog catalog;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _Section(
      title: 'Personal records',
      trailing: Tag.primary('${records.length}', icon: Icons.emoji_events),
      child: Column(
        children: [
          for (final r in records.take(5))
            Pressable(
              onTap: () => context.push(Routes.exercise(r.exerciseCode)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            catalog.exerciseByCode(r.exerciseCode)?.name ??
                                r.exerciseCode,
                            style: text.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${formatShortDate(parseIsoDate(r.date))} · '
                            '${r.kind == core.RecordKind.weight ? 'heaviest set' : 'most reps for the weight'}',
                            style: text.bodySmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${formatNumber(r.weightKg)} kg × ${r.reps}',
                      style: text.titleMedium,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BadgeSection extends StatelessWidget {
  const _BadgeSection(this.badges);

  final List<core.Badge> badges;

  @override
  Widget build(BuildContext context) {
    final unlocked = badges.where((b) => b.unlockedOn != null).length;
    // Unlocked first, then the closest ones.
    final sorted = [...badges]
      ..sort((a, b) {
        double rank(core.Badge x) =>
            x.unlockedOn != null ? 2 : x.progress / x.target;
        return rank(b).compareTo(rank(a));
      });
    return _Section(
      title: 'Badges',
      trailing: Tag('$unlocked of ${badges.length}'),
      child: LayoutBuilder(
        builder: (context, box) => Wrap(
          runSpacing: 16,
          children: [
            for (final b in sorted)
              SizedBox(
                width: box.maxWidth / 4,
                child: Pressable(
                  onTap: () => _show(context, b),
                  semanticLabel: '${b.title}, ${b.description}',
                  child: Column(
                    children: [
                      Medal(badge: b, size: 58),
                      const SizedBox(height: 6),
                      Text(
                        b.title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static void _show(BuildContext context, core.Badge b) {
    final text = Theme.of(context).textTheme;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: AppColors.surfaceAlt,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Medal(badge: b, size: 132),
              const SizedBox(height: 16),
              Text(b.title, style: text.headlineSmall),
              const SizedBox(height: 4),
              Text(b.description, style: text.bodyLarge),
              const SizedBox(height: 8),
              Text(
                b.unlockedOn == null
                    ? '${formatNumber(b.progress, maxDecimals: 1)} of '
                          '${formatNumber(b.target)}'
                    : 'Unlocked on ${formatLongDate(parseIsoDate(b.unlockedOn!))}',
                style: text.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
