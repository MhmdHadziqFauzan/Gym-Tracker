import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/widgets/motion.dart';
import '../../domain/catalog.dart';
import '../../domain/format.dart';
import '../../domain/program.dart';
import '../../domain/session.dart';

/// Home ("Hari Ini"): today's training card, the week strip and a report of
/// the last sessions.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = ref.watch(todayProgramProvider);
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
      body: SafeArea(
        bottom: false,
        child: program.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => _Message('Gagal memuat program.\n$e'),
          data: (snapshot) {
            final day = snapshot?.day;
            if (day == null || catalog == null) {
              return const _Message('Menyiapkan program latihan...');
            }
            var i = 0;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                FadeSlideIn(
                  index: i++,
                  child: _Header(
                    name: name,
                    today: today,
                    pending: snapshot!.hasPendingWrites,
                  ),
                ),
                const SizedBox(height: 20),
                FadeSlideIn(
                  index: i++,
                  child: _WeekStrip(
                    today: today,
                    trainedDates: {for (final r in reports) r.session.date},
                  ),
                ),
                const SizedBox(height: 20),
                FadeSlideIn(
                  index: i++,
                  child: _TodayCard(day: day, catalog: catalog),
                ),
                const SizedBox(height: 24),
                FadeSlideIn(
                  index: i++,
                  child: Text(
                    'Minggu ini',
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
                    'Laporan terakhir',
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
                        child: _ReportTile(
                          report: report,
                          isToday: report.session.date == formatIsoDate(today),
                        ),
                      ),
                    ),
              ],
            );
          },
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
    final shown = (name == null || name!.isEmpty) ? 'Atlet' : name!;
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
              Text('Halo, $shown', style: text.headlineSmall),
            ],
          ),
        ),
        _SyncBadge(pending: pending),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, color: AppColors.onSurfaceVariant),
          onSelected: (_) => ref.read(authRepositoryProvider).signOut(),
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'logout', child: Text('Keluar')),
          ],
        ),
      ],
    );
  }
}

/// Monday..Sunday of this week: today in lime, trained days with a dot.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.today, required this.trainedDates});

  final DateTime today;
  final Set<String> trainedDates;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final monday = mondayOf(today);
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
                final isToday =
                    date.day == today.day && date.month == today.month;
                final trained = trainedDates.contains(formatIsoDate(date));
                final fg = isToday ? AppColors.onPrimary : AppColors.onSurface;
                return AnimatedContainer(
                  duration: Motion.normal,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: isToday ? AppColors.primary : AppColors.surfaceAlt,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isToday ? AppColors.primary : AppColors.border,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        weekdayShort(date.weekday),
                        style: text.labelSmall?.copyWith(
                          color: isToday ? fg : AppColors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${date.day}',
                        style: text.titleMedium?.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      AnimatedOpacity(
                        opacity: trained ? 1 : 0,
                        duration: Motion.normal,
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isToday
                                ? AppColors.onPrimary
                                : AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// "Latihan hari ini" with progress and the start button.
class _TodayCard extends ConsumerWidget {
  const _TodayCard({required this.day, required this.catalog});

  final ProgramDay day;
  final Catalog catalog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    if (day.isRestDay) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              const Icon(
                Icons.self_improvement,
                size: 40,
                color: AppColors.primary,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Hari istirahat', style: text.titleLarge),
                    Text(
                      'Otot tumbuh saat istirahat. Sampai besok!',
                      style: text.bodyMedium?.copyWith(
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

    final session = ref.watch(todaySessionProvider);
    final done = ref.watch(todayDoneCodesProvider);
    final codes = {for (final e in day.exercises) e.exerciseCode};
    final doneCount = codes.where(done.contains).length;
    final total = codes.length;
    final finished = session?.isFinished ?? false;
    final started = session != null || doneCount > 0;
    final progress = finished ? 1.0 : (total == 0 ? 0.0 : doneCount / total);
    final setCount = day.exercises.fold(0, (sum, e) => sum + e.sets);
    final treadmill = day.treadmill;

    final equipment = <Equipment>[
      for (final id in {
        for (final e in day.exercises)
          catalog.exerciseByCode(e.exerciseCode)?.equipmentId,
        if (treadmill != null)
          catalog.exerciseByCode(treadmill.exerciseCode)?.equipmentId,
      })
        ?catalog.equipmentById(id ?? ''),
    ];

    final label = finished
        ? 'Lihat ringkasan'
        : started
        ? 'Lanjutkan latihan'
        : 'Mulai latihan';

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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    finished
                        ? const Tag.primary('SELESAI', icon: Icons.check)
                        : const Tag('LATIHAN HARI INI'),
                    const SizedBox(height: 10),
                    Text(day.title, style: text.displaySmall),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (total > 0) '$total gerakan · $setCount set',
                        if (treadmill != null)
                          'treadmill ${treadmill.minutes} mnt',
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
          const SizedBox(height: 18),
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
              onPressed: () => _open(context, ref, session),
              icon: Icon(
                finished ? Icons.insights : Icons.play_arrow_rounded,
                size: 26,
              ),
              label: Text(label),
            ),
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context, WidgetRef ref, SessionInfo? session) {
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
            now: now,
          );
    }
    context.push(Routes.session);
  }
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
          child: _Stat(label: 'Sesi', value: sessions),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Stat(label: 'Set', value: sets),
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
        ? 'Latihan'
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
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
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
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: text.titleMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isToday) ...[
                        const SizedBox(width: 8),
                        const Tag('HARI INI'),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${report.exerciseCount} gerakan · ${report.setCount} set',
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
                'Belum ada latihan tercatat. Laporan muncul di sini setelah sesi pertama anda.',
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
      message: pending ? 'Tersimpan di HP' : 'Tersinkron',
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
