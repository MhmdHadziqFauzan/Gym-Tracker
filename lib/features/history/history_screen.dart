import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home_shell.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/day_icon.dart';
import '../../app/widgets/load_error.dart';
import '../../app/widgets/motion.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';

/// Riwayat (spec 7.3, M4): sessions per month, newest first. A tap opens
/// the session's sets.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final sessionsAsync = ref.watch(historySessionsProvider);
    final sessions = sessionsAsync.value ?? const [];
    final entries = HistoryEntry.build(
      sessions,
      ref.watch(historySetsProvider).value ?? const [],
      ref.watch(historyCardioProvider).value ?? const [],
    );
    final limit = ref.watch(historyLimitProvider);
    final today = formatIsoDate(ref.watch(clockProvider)());

    final months = <String, List<HistoryEntry>>{};
    for (final e in entries) {
      (months[e.session.date.substring(0, 7)] ??= []).add(e);
    }
    final volume = entries.fold(0.0, (sum, e) => sum + e.report.volumeKg);

    var i = 0;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: sessionsAsync.hasError && sessions.isEmpty
            ? const LoadError('Could not load your history.')
            : sessionsAsync.isLoading && sessions.isEmpty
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
                    child: Text('History', style: text.headlineMedium),
                  ),
                  const SizedBox(height: 4),
                  FadeSlideIn(
                    index: i++,
                    child: Text(
                      entries.isEmpty
                          ? 'Logged workouts show up here.'
                          : '${plural(entries.length, 'session')} · '
                                '${formatNumber(volume.round())} kg volume',
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (entries.isEmpty)
                    FadeSlideIn(index: i++, child: const _Empty())
                  else
                    for (final MapEntry(key: month, value: list)
                        in months.entries) ...[
                      FadeSlideIn(
                        index: i++,
                        child: _MonthHeader(month: month, entries: list),
                      ),
                      const SizedBox(height: 10),
                      for (final e in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: FadeSlideIn(
                            index: i++,
                            child: HistoryTile(
                              entry: e,
                              isToday: e.session.date == today,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                  if (sessions.length >= limit)
                    Center(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            ref.read(historyLimitProvider.notifier).more(),
                        icon: const Icon(Icons.expand_more_rounded),
                        label: const Text('Load more'),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({required this.month, required this.entries});

  /// `YYYY-MM`.
  final String month;
  final List<HistoryEntry> entries;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final date = parseIsoDate('$month-01');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: Text(
            formatMonthYear(date),
            style: text.titleLarge,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          plural(entries.length, 'session'),
          style: text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// One session in the history list (also used on the home screen).
class HistoryTile extends StatelessWidget {
  const HistoryTile({super.key, required this.entry, this.isToday = false});

  final HistoryEntry entry;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final session = entry.session;
    final report = entry.report;
    final date = parseIsoDate(session.date);
    final title = session.title.isEmpty ? 'Workout' : session.title;
    final details = [
      if (report.exerciseCount > 0)
        '${plural(report.exerciseCount, 'exercise')} · ${plural(report.setCount, 'set')}',
      if (entry.cardioMinutes > 0) 'treadmill ${entry.cardioMinutes} min',
      if (entry.durationMinutes case final m? when m > 0) '$m min',
    ];
    return Pressable(
      onTap: () => context.push(Routes.historyDetail(session.id)),
      semanticLabel: '$title, ${formatLongDate(date)}',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _DateBlock(date: date),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (session.kind case final kind?) ...[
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
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      details.isEmpty ? 'No sets' : details.join(' · '),
                      style: text.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                    if (isToday || !session.isFinished) ...[
                      const SizedBox(height: 8),
                      Tag(isToday ? 'TODAY' : 'UNFINISHED'),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatNumber(report.volumeKg.round()),
                    style: text.titleLarge?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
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
      ),
    );
  }
}

class _DateBlock extends StatelessWidget {
  const _DateBlock({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            weekdayShort(date.weekday),
            style: text.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          Text(
            '${date.day}',
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
        child: Column(
          children: [
            const Icon(
              Icons.history_rounded,
              size: 48,
              color: AppColors.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text('No workouts yet', style: text.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Finish a session from the Today tab and it will be '
              'logged here.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
