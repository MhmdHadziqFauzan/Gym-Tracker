import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../app/widgets/body_map.dart';
import '../../app/widgets/motion.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';
import '../../src/rust/api/insights.dart' as insights;
import '../../src/rust/api/model.dart' as core;

/// After a workout: what was trained, how it compares with last time, new
/// records, and a picture of it to share.
class SessionRecap extends ConsumerStatefulWidget {
  const SessionRecap({
    super.key,
    required this.title,
    required this.report,
    required this.minutes,
  });

  final String title;
  final SessionReport report;
  final int? minutes;

  @override
  ConsumerState<SessionRecap> createState() => _SessionRecapState();
}

class _SessionRecapState extends ConsumerState<SessionRecap> {
  final _card = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final boundary =
          _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/workout-${widget.report.session.id}.png');
      await file.writeAsBytes(png!.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: 'image/png')]),
      );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not share the picture: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant);
    final catalog = ref.watch(catalogProvider).value;
    final session = widget.report.session;
    final sets = ref.watch(todaySetsProvider);
    final previous = [
      for (final s
          in ref.watch(recentSessionsProvider).value ?? const <SessionInfo>[])
        if (s.date.compareTo(session.date) < 0 && s.dayId == session.dayId) s,
    ].firstOrNull;
    final comparison = insights.compareSessions(
      current: [for (final s in sets) s.record],
      previous: [
        for (final s
            in ref.watch(recentSetsProvider).value ?? const <LoggedSet>[])
          if (s.sessionId == previous?.id) s.record,
      ],
    );
    final records = [
      for (final code in {for (final s in sets) s.exerciseCode})
        ?_recordOf(code, sets),
    ];
    final main = <core.Muscle>{}, helping = <core.Muscle>{};
    for (final s in sets) {
      final e = catalog?.exerciseByCode(s.exerciseCode);
      main.addAll(e?.primary ?? const []);
      helping.addAll(e?.secondary ?? const []);
    }
    final picture = insights.volumePicture(volumeKg: comparison.volumeKg);
    final change = comparison.changePercent;

    return Column(
      children: [
        RepaintBoundary(
          key: _card,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF26301A), Color(0xFF14171C)],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(widget.title, style: text.headlineSmall),
                    ),
                    Text(
                      formatShortDate(parseIsoDate(session.date)),
                      style: muted,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                BodyMap(
                  height: 200,
                  semanticLabel: 'Muscles trained today',
                  colorOf: (m) => main.contains(m)
                      ? AppColors.primary
                      : helping.contains(m)
                      ? AppColors.chart[2]
                      : null,
                ),
                const SizedBox(height: 14),
                Text(
                  '${formatNumber(comparison.volumeKg.round())} kg lifted',
                  style: text.headlineMedium,
                ),
                if (picture.isNotEmpty) Text('That is $picture.', style: muted),
                const SizedBox(height: 10),
                Text(
                  [
                    plural(widget.report.exerciseCount, 'exercise'),
                    plural(widget.report.setCount, 'set'),
                    if (widget.minutes case final m?) '$m min',
                  ].join(' · '),
                  style: muted,
                ),
                for (final s in records)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.emoji_events_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${catalog?.exerciseByCode(s.exerciseCode)?.name ?? s.exerciseCode}: '
                            '${formatKg(s.weightKg!)} × ${s.reps}',
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Icon(
              change != null && change > 1
                  ? Icons.trending_up_rounded
                  : Icons.timeline_rounded,
              color: AppColors.primary,
            ),
            title: Text(comparison.message),
            subtitle: change == null
                ? null
                : Text(
                    '${change >= 0 ? '+' : '−'}${change.abs().round()}% volume '
                    'against ${formatShortDate(parseIsoDate(previous!.date))}',
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Pressable(
          onTap: _busy ? null : _share,
          child: const Padding(
            padding: EdgeInsets.all(10),
            child: Tag('Share picture', icon: Icons.ios_share_rounded),
          ),
        ),
      ],
    );
  }

  /// Today's best set of [code] when it beats everything before today.
  LoggedSet? _recordOf(String code, List<LoggedSet> sets) {
    final best = ref.watch(previousBestProvider(code)).value;
    if (best == null) return null;
    LoggedSet? found;
    for (final s in sets) {
      if (s.exerciseCode != code || s.weightKg == null) continue;
      final kind = insights.checkRecord(
        bestWeightKg: best.bestWeightKg,
        bestE1RmKg: best.bestE1RmKg,
        weightKg: s.weightKg!,
        reps: s.reps ?? 0,
      );
      if (kind != null && (found == null || s.weightKg! > found.weightKg!)) {
        found = s;
      }
    }
    return found;
  }
}
