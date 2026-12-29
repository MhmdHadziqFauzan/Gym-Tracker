import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home_shell.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/day_icon.dart';
import '../../app/widgets/motion.dart';
import '../../data/user_repository.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/program.dart';
import '../../domain/session.dart';
import '../nutrition/fuel_card.dart';
import '../session/rest_timer.dart';
import '../settings/settings_screen.dart';
import '../update/update_prompt.dart';
import 'rest_day_lock.dart';

/// Home ("Hari Ini"): today's training card with the day-type picker, the
/// week strip and a report of the last sessions.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = ref.watch(programProvider);
    final catalog = ref.watch(catalogProvider).value;
    final today = ref.watch(clockProvider)();
    final name = ref.watch(authStateProvider).value?.displayName;
    final sessions = ref.watch(recentSessionsProvider).value ?? const [];
    final sets = ref.watch(recentSetsProvider).value ?? const [];
    final reports = SessionReport.build(
      sessions,
      sets,
    ).where((r) => r.setCount > 0 || r.session.isFinished).toList();

    return Scaffold(
      body: UpdatePrompt(
        child: SafeArea(
          bottom: false,
          child: program.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _Message('Could not load your program.\n$e'),
            data: (snapshot) {
              if (snapshot == null ||
                  snapshot.days.isEmpty ||
                  catalog == null) {
                return const _Message('Setting up your program...');
              }
              var i = 0;
              return ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  HomeShell.bottomInset(context),
                ),
                children: [
                  FadeSlideIn(
                    index: i++,
                    child: _Header(
                      name: name,
                      today: today,
                      pending: snapshot.hasPendingWrites,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FadeSlideIn(
                    index: i++,
                    child: _WeekStrip(
                      today: today,
                      trained: {
                        for (final r in reports) r.session.date: r.session.kind,
                        // Marked as soon as the workout is started.
                        if (ref.watch(todaySessionProvider) case final s?
                            when s.kind != null)
                          s.date: s.kind,
                      },
                      restDays: {
                        for (final s in sessions)
                          if (s.isRest) s.date,
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  FadeSlideIn(
                    index: i++,
                    child: _TodayCard(program: snapshot, catalog: catalog),
                  ),
                  const SizedBox(height: 12),
                  FadeSlideIn(index: i++, child: const FuelCard()),
                  const SizedBox(height: 24),
                  FadeSlideIn(
                    index: i++,
                    child: Text(
                      'This week',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FadeSlideIn(
                    index: i++,
                    child: _WeekStats(today: today, reports: reports),
                  ),
                  const SizedBox(height: 28),
                  FadeSlideIn(
                    index: i++,
                    child: Text(
                      'Recent workouts',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (reports.isEmpty)
                    FadeSlideIn(index: i++, child: const _EmptyReport())
                  else
                    for (final report in reports.take(5))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: FadeSlideIn(
                          index: i++,
                          child: Pressable(
                            onTap: () => context.push(
                              Routes.historyDetail(report.session.id),
                            ),
                            child: _ReportTile(
                              report: report,
                              isToday:
                                  report.session.date == formatIsoDate(today),
                            ),
                          ),
                        ),
                      ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({
    required this.name,
    required this.today,
    required this.pending,
  });

  final String? name;
  final DateTime today;
  final bool pending;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final shown = (name == null || name!.isEmpty) ? 'Athlete' : name!;
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.surfaceAlt,
            border: Border.all(color: AppColors.primary, width: 2),
          ),
          child: Text(
            shown.characters.first.toUpperCase(),
            style: text.titleLarge?.copyWith(color: AppColors.primary),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${ProgramDay.weekdayName(today.weekday)}, ${formatDayMonth(today)}',
                style: text.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              Text('Hi, $shown', style: text.headlineSmall),
            ],
          ),
        ),
        _SyncBadge(pending: pending),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, color: AppColors.onSurfaceVariant),
          onSelected: (value) => value == 'settings'
              ? context.push(Routes.settings)
              : confirmSignOut(context, ref),
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'settings', child: Text('Settings')),
            PopupMenuItem(value: 'logout', child: Text('Sign out')),
          ],
        ),
      ],
    );
  }
}

/// Monday to Sunday, today in lime. A small badge says what was trained: Ph,
/// Pl, L, Fb, or R for a rest day (owner, 2026-12-28). Today's badge is lime
/// as well, also for a rest day (owner, 2026-12-29).
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.today,
    required this.trained,
    required this.restDays,
  });

  final DateTime today;

  /// Date → day type of the session that day (`null` = treadmill only).
  final Map<String, DayKind?> trained;

  /// Dates marked with "Rest Day".
  final Set<String> restDays;

  @override
  Widget build(BuildContext context) {
    final monday = mondayOf(today);
    final todayIso = formatIsoDate(today);
    // Days before the very first workout are no rest days.
    final first = trained.keys.fold<String?>(
      null,
      (a, b) => a == null || b.compareTo(a) < 0 ? b : a,
    );
    return Row(
      children: [
        for (var d = 0; d < 7; d++)
          Expanded(
            child: Builder(
              builder: (context) {
                final date = DateTime(
                  monday.year,
                  monday.month,
                  monday.day + d,
                );
                final iso = formatIsoDate(date);
                return _WeekDay(
                  date: date,
                  isToday: iso == todayIso,
                  trained: trained.containsKey(iso),
                  kind: trained[iso],
                  // Unless marked, today can still become a workout.
                  rest:
                      !trained.containsKey(iso) &&
                      (restDays.contains(iso) ||
                          iso.compareTo(todayIso) < 0 &&
                              first != null &&
                              iso.compareTo(first) > 0),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _WeekDay extends StatelessWidget {
  const _WeekDay({
    required this.date,
    required this.isToday,
    required this.trained,
    required this.kind,
    required this.rest,
  });

  final DateTime date;
  final bool isToday;
  final bool trained;
  final DayKind? kind;
  final bool rest;

  static const _badge = 20.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (code, name) = rest
        ? ('R', 'rest day')
        : !trained
        ? (null, 'no workout')
        : switch (kind) {
            DayKind.push => ('Ph', 'Push'),
            DayKind.pull => ('Pl', 'Pull'),
            DayKind.leg => ('L', 'Leg Day'),
            DayKind.fullBody => ('Fb', 'Full Body'),
            null => ('C', 'cardio'),
          };
    final (badgeColor, badgeText) = rest && !isToday
        ? (AppColors.error, Colors.white)
        : (AppColors.primary, AppColors.onPrimary);

    return Semantics(
      container: true,
      label: '${weekdayShort(date.weekday)} ${date.day}, $name',
      excludeSemantics: true,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            width: double.infinity,
            // The badge sits on the lower edge.
            margin: const EdgeInsets.fromLTRB(3, 0, 3, _badge / 2),
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 11),
            decoration: BoxDecoration(
              color: isToday
                  ? AppColors.primary
                  : rest
                  ? AppColors.surfaceMuted
                  : AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isToday
                    ? AppColors.primary
                    : rest
                    ? AppColors.surfaceMuted
                    : AppColors.border,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Text(
                    weekdayShort(date.weekday),
                    style: text.labelSmall?.copyWith(
                      height: 1.2,
                      color: isToday
                          ? AppColors.onPrimary
                          : AppColors.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '${date.day}',
                    style: text.titleMedium?.copyWith(
                      height: 1.2,
                      color: isToday
                          ? AppColors.onPrimary
                          : AppColors.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (code != null)
            Container(
              width: _badge,
              height: _badge,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: badgeColor,
                // Cuts the badge out of the card; lime on lime needs more.
                border: Border.all(
                  color: AppColors.surface,
                  width: isToday ? 2.5 : 1.5,
                ),
                boxShadow: isToday
                    ? const [
                        BoxShadow(color: AppColors.surface, spreadRadius: 1),
                      ]
                    : null,
              ),
              child: Text(
                code,
                textScaler: TextScaler.noScaling,
                style: text.labelSmall?.copyWith(
                  fontSize: 9.5,
                  height: 1,
                  letterSpacing: 0,
                  color: badgeText,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Latihan hari ini": the user picks Full Body / Push / Pull (owner,
/// 2026-12-24), with the recommended one marked, then starts. Once a set
/// is logged the day type is fixed and the card shows the progress.
class _TodayCard extends ConsumerStatefulWidget {
  const _TodayCard({required this.program, required this.catalog});

  final ProgramSnapshot program;
  final Catalog catalog;

  @override
  ConsumerState<_TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends ConsumerState<_TodayCard> {
  /// Picked before starting; `null` = the recommended / started one.
  DayKind? _kind;
  final _variants = <DayKind, String>{};

  /// Same order as the suggested rotation (owner, 2026-12-24).
  static const _order = [
    DayKind.push,
    DayKind.pull,
    DayKind.leg,
    DayKind.fullBody,
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final program = widget.program;
    final marked = ref.watch(todaySessionProvider);
    final resting = marked?.isRest ?? false;
    final session = resting ? null : marked;
    final done = ref.watch(todayDoneCodesProvider);
    final suggestion = ref.watch(daySuggestionProvider);
    final recommended = DayKind.ofCore(suggestion.dayType);

    final started = program.byId(session?.dayId ?? '');
    final finished = session?.isFinished ?? false;
    // The day type is fixed once something was logged.
    // A treadmill-only session (M4) has no day type to pick.
    final cardioOnly =
        started != null &&
        started.exercises.isEmpty &&
        started.treadmill != null;
    final fixed =
        finished || (session != null && (done.isNotEmpty || cardioOnly));

    String suggestedVariant(DayKind kind) => switch (kind) {
      DayKind.push => suggestion.pushVariant,
      DayKind.pull => suggestion.pullVariant,
      DayKind.leg || DayKind.fullBody => '',
    };
    String variantOf(DayKind kind) =>
        _variants[kind] ??
        (started?.kind == kind ? started!.variant : suggestedVariant(kind));

    final kind = fixed ? started?.kind : _kind ?? started?.kind ?? recommended;
    final day = fixed
        ? started
        : kind == null
        ? null
        : program.pick(kind, variantOf(kind));

    // The program's exercises plus those added during today's session
    // ("Tambah latihan").
    final inProgram = {
      for (final e in day?.exercises ?? const <ProgramExercise>[])
        e.exerciseCode,
    };
    final exercises = [
      ...?day?.exercises,
      if (session != null && session.dayId == day?.dayId)
        for (final e in session.extras)
          if (!inProgram.contains(e.exerciseCode)) e,
    ];
    final codes = {for (final e in exercises) e.exerciseCode};
    final skipped = session?.skipped ?? const <String>{};
    final treadmill = day?.treadmill;
    // The treadmill is one step of the day too: 5 exercises + 1 treadmill
    // = 6 (owner, 2026-12-24). Only steps of today's own session count.
    final cardioDone =
        session != null &&
        treadmill != null &&
        (ref.watch(todayCardioCodesProvider).value ?? const {}).isNotEmpty;
    // The ring fills with every handled step, but its label counts only the
    // logged ones, so "1/6" stays honest after skipping four.
    final doneCount = codes.where(done.contains).length + (cardioDone ? 1 : 0);
    final skippedCount = codes
        .where((c) => skipped.contains(c) && !done.contains(c))
        .length;
    final total = codes.length + (treadmill != null ? 1 : 0);
    final progress = finished
        ? 1.0
        : (total == 0 ? 0.0 : (doneCount + skippedCount) / total);
    final setCount = exercises.fold(0, (sum, e) => sum + e.sets);

    final equipment = <Equipment>[
      for (final id in {
        for (final e in exercises)
          widget.catalog.exerciseByCode(e.exerciseCode)?.equipmentId,
        if (treadmill != null)
          widget.catalog.exerciseByCode(treadmill.exerciseCode)?.equipmentId,
      })
        ?widget.catalog.equipmentById(id ?? ''),
    ];

    final label = finished
        ? 'View summary'
        : session != null
        ? 'Continue workout'
        : 'Start workout';

    final card = Container(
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: finished
                              ? const Tag.primary('DONE', icon: Icons.check)
                              : Tag(
                                  fixed ? 'TODAY\'S WORKOUT' : 'PICK A WORKOUT',
                                ),
                        ),
                        if (session != null) ...[
                          const SizedBox(width: 6),
                          _ResetButton(onPressed: () => _reset(session)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    AnimatedSwitcher(
                      duration: Motion.normal,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [...previous, ?current],
                      ),
                      child: Row(
                        key: ValueKey(day?.dayId),
                        children: [
                          if (cardioOnly && fixed) ...[
                            const Icon(
                              Icons.directions_walk_rounded,
                              size: 34,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 10),
                          ] else if (kind != null) ...[
                            DayIcon(kind: kind, size: 34),
                            const SizedBox(width: 10),
                          ],
                          // Long titles ("Cardio (opsional)") shrink to
                          // fit next to the ring instead of being cut.
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                day?.title ?? '–',
                                style: text.displaySmall,
                                maxLines: 1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (codes.isNotEmpty)
                          '${plural(codes.length, 'exercise')} · ${plural(setCount, 'set')}',
                        if (skippedCount > 0) '$skippedCount skipped',
                        if (treadmill != null)
                          'treadmill ${treadmill.minutes} min',
                      ].join(' · '),
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (total > 0)
                ProgressRing(
                  value: progress,
                  size: 72,
                  child: Text(
                    '$doneCount/$total',
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          if (!fixed) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                for (final (i, k) in _order.indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: _DayTypeTile(
                      kind: k,
                      variant: variantOf(k),
                      selected: k == kind,
                      recommended: k == recommended,
                      readiness: ref.watch(
                        dayReadinessProvider(
                          program.pick(k, variantOf(k))?.dayId ?? '',
                        ),
                      ),
                      available: program.ofKind(k).isNotEmpty,
                      onTap: () => _choose(k, variantOf(k)),
                    ),
                  ),
                ],
              ],
            ),
            if (kind != null && program.ofKind(kind).length > 1) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    'Variant',
                    style: text.labelMedium?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  for (final d in program.ofKind(kind)) ...[
                    ChoiceChip(
                      label: Text(d.variant.isEmpty ? d.title : d.variant),
                      selected: d.dayId == day?.dayId,
                      onSelected: (_) => _choose(kind, d.variant),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    suggestion.reason,
                    style: text.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: Stack(
              children: [
                for (final (i, eq) in equipment.take(6).indexed)
                  Positioned(
                    left: i * 38.0,
                    child: Container(
                      width: 52,
                      height: 52,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.surfaceMuted,
                        border: Border.all(
                          color: AppColors.surfaceAlt,
                          width: 3,
                        ),
                      ),
                      child: SvgPicture.asset(eq.artAsset),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: day == null || (kind == null && !cardioOnly)
                  ? null
                  : () => _open(session, day, kind),
              icon: Icon(
                finished ? Icons.insights : Icons.play_arrow_rounded,
                size: 26,
              ),
              label: Text(label),
            ),
          ),
          if (!fixed) ...[
            const SizedBox(height: 4),
            Center(
              child: TextButton.icon(
                onPressed: _markRestDay,
                icon: const Icon(Icons.bedtime_rounded),
                label: const Text('Rest Day'),
              ),
            ),
          ],
        ],
      ),
    );
    return RestDayLock(
      locked: resting,
      today: ref.watch(clockProvider)(),
      onUnlock: () => _unlock(marked!),
      child: card,
    );
  }

  void _markRestDay() {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    HapticFeedback.mediumImpact();
    ref
        .read(sessionRepositoryProvider)
        .markRestDay(uid, ref.read(todaySessionIdProvider));
  }

  /// Takes the rest day back: the day is open again.
  Future<void> _unlock(SessionInfo restDay) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt,
        title: const Text('Feeling like training after all?'),
        content: const Text(
          'Today is still your day off, no pressure. Unlock it and your '
          'workout is ready when you are.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Nah, keep resting'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes, let\'s train'),
          ),
        ],
      ),
    );
    final uid = ref.read(uidProvider);
    if (ok != true || uid == null || !mounted) return;
    ref
        .read(sessionRepositoryProvider)
        .resetSession(
          uid,
          sessionId: restDay.id,
          sets: const [],
          cardioCodes: const [],
        );
  }

  /// Deletes today's session with its sets and treadmill, after asking
  /// (owner, 2026-12-24: small "reset training" button next to the tag).
  Future<void> _reset(SessionInfo session) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt,
        title: const Text('Reset today\'s workout?'),
        content: const Text(
          'All of today\'s sets, treadmill and session status are deleted. '
          'You can pick a workout and start over.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    final uid = ref.read(uidProvider);
    if (ok != true || uid == null || !mounted) return;
    ref
        .read(sessionRepositoryProvider)
        .resetSession(
          uid,
          sessionId: session.id,
          sets: ref.read(todaySetsProvider),
          cardioCodes: [
            for (final e in widget.catalog.exercises)
              if (e.kind == ExerciseKind.cardio) e.code,
          ],
        );
    ref.read(restTimerProvider.notifier).stop();
    HapticFeedback.mediumImpact();
    setState(() {
      _kind = null;
      _variants.clear();
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Today\'s workout was reset')),
      );
  }

  /// Picks a day type. A started session without sets switches with it.
  void _choose(DayKind kind, String variant) {
    HapticFeedback.selectionClick();
    setState(() {
      _kind = kind;
      _variants[kind] = variant;
    });
    final session = ref.read(todaySessionProvider);
    final uid = ref.read(uidProvider);
    final day = widget.program.pick(kind, variant);
    if (session == null || uid == null || day == null) return;
    if (day.dayId == session.dayId) return;
    ref
        .read(sessionRepositoryProvider)
        .changeDay(
          uid,
          sessionId: session.id,
          dayId: day.dayId,
          title: day.title,
          dayType: kind.id,
        );
  }

  void _open(SessionInfo? session, ProgramDay day, DayKind? kind) {
    final uid = ref.read(uidProvider);
    if (uid == null) return;
    if (session == null) {
      final now = ref.read(clockProvider)();
      ref
          .read(sessionRepositoryProvider)
          .startSession(
            uid,
            sessionId: ref.read(todaySessionIdProvider),
            date: formatIsoDate(now),
            dayId: day.dayId,
            title: day.title,
            dayType: kind?.id,
            now: now,
          );
    }
    context.push(Routes.session);
  }
}

/// Small round "reset" button that sits next to the status tag.
class _ResetButton extends StatelessWidget {
  const _ResetButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Reset today\'s workout',
    child: Material(
      color: AppColors.surfaceMuted,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.restart_alt_rounded,
                size: 15,
                color: AppColors.onSurfaceVariant,
              ),
              const SizedBox(width: 3),
              Text(
                'Reset',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DayTypeTile extends StatelessWidget {
  const _DayTypeTile({
    required this.kind,
    required this.variant,
    required this.selected,
    required this.recommended,
    required this.readiness,
    required this.available,
    required this.onTap,
  });

  final DayKind kind;
  final String variant;
  final bool selected;
  final bool recommended;

  /// 0..1, how rested the muscles of this day are.
  final double readiness;
  final bool available;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = [kind.label, if (variant.isNotEmpty) variant].join(' ');
    return Pressable(
      onTap: available ? onTap : null,
      semanticLabel: [
        name,
        if (recommended) 'suggested',
        '${(readiness * 100).round()}% rested',
      ].join(', '),
      child: AnimatedContainer(
        duration: Motion.normal,
        curve: Motion.curve,
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.14)
              : AppColors.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: AnimatedOpacity(
          duration: Motion.normal,
          opacity: available ? 1 : 0.35,
          child: Column(
            children: [
              SizedBox(
                height: 18,
                child: recommended
                    ? FittedBox(
                        child: Tag.primary(
                          'SUGGESTED',
                          icon: Icons.star_rounded,
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 6),
              DayIcon(
                kind: kind,
                size: 44,
                color: selected ? AppColors.primary : AppColors.onSurface,
              ),
              const SizedBox(height: 6),
              // Four tiles share the row: long names shrink, never cut.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  name,
                  maxLines: 1,
                  style: text.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: selected ? AppColors.primary : null,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              _ReadinessBar(readiness),
            ],
          ),
        ),
      ),
    );
  }
}

/// How rested the muscles of a day are, as a small battery with its number.
class _ReadinessBar extends StatelessWidget {
  const _ReadinessBar(this.value);

  final double value;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: Motion.reduced(context) ? Duration.zero : Motion.slow * 2,
    curve: Motion.curve,
    builder: (context, v, _) => Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 5,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                const Positioned.fill(
                  child: ColoredBox(color: AppColors.surfaceMuted),
                ),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: v,
                  child: ColoredBox(
                    color: RecoveryColors.of(value),
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          child: Text(
            '${(v * 100).round()}% rested',
            maxLines: 1,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
      ],
    ),
  );
}

class _WeekStats extends StatelessWidget {
  const _WeekStats({required this.today, required this.reports});

  final DateTime today;
  final List<SessionReport> reports;

  @override
  Widget build(BuildContext context) {
    final monday = formatIsoDate(mondayOf(today));
    final week = reports.where((r) => r.session.date.compareTo(monday) >= 0);
    final sessions = week.length;
    final sets = week.fold(0, (sum, r) => sum + r.setCount);
    final volume = week.fold(0.0, (sum, r) => sum + r.volumeKg);
    return Row(
      children: [
        Expanded(
          child: _Stat(label: 'Sessions', value: sessions),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Stat(label: 'Sets', value: sets),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Stat(label: 'Kg volume', value: volume.round()),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(end: value.toDouble()),
              duration: Motion.reduced(context)
                  ? Duration.zero
                  : Motion.slow * 2,
              curve: Motion.curve,
              builder: (context, v, _) => Text(
                formatNumber(v.round()),
                style: text.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.labelMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.report, required this.isToday});

  final SessionReport report;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final date = parseIsoDate(report.session.date);
    final title = report.session.title.isEmpty
        ? 'Workout'
        : report.session.title;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.all(4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  children: [
                    Text(
                      weekdayShort(date.weekday),
                      style: text.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '${date.day}',
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (report.session.kind case final kind?) ...[
                        DayIcon(kind: kind, size: 18),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          title,
                          style: text.titleMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isToday) ...[
                        const SizedBox(width: 8),
                        const Tag('TODAY'),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${plural(report.exerciseCount, 'exercise')} · ${plural(report.setCount, 'set')}',
                    style: text.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatNumber(report.volumeKg.round()),
                  style: text.titleMedium?.copyWith(color: AppColors.primary),
                ),
                Text(
                  'kg volume',
                  style: text.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyReport extends StatelessWidget {
  const _EmptyReport();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            const Icon(
              Icons.bar_chart_rounded,
              color: AppColors.onSurfaceVariant,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'No workouts logged yet. They show up here after your first session.',
                style: text.bodyMedium?.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Tersimpan di HP" until Firestore confirms the write, then "Tersinkron".
class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.pending});

  final bool pending;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: pending ? 'Saved on phone' : 'Synced',
      child: AnimatedSwitcher(
        duration: Motion.normal,
        child: Icon(
          pending ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined,
          key: ValueKey(pending),
          color: pending ? AppColors.onSurfaceVariant : AppColors.primary,
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ),
  );
}
