import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/format.dart';
import '../../domain/session.dart';

/// Where the workout time went: net time, a bar with every part, and training
/// against cardio (owner, 2026-12-30). The rows are the legend of the bar.
class TimeSplitCard extends StatelessWidget {
  const TimeSplitCard(this.time, {super.key});

  final TimeSplit time;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant);
    final parts = [
      ('Training', time.training, TimeColors.training),
      ('Cardio', time.cardio, TimeColors.cardio),
      if (time.rest case final rest?) ('Rest', rest, TimeColors.rest),
      if (time.rest != null) ('Over-rest', time.overRest, TimeColors.overRest),
      ('Pause', time.paused, TimeColors.pause),
    ];
    final shown = [
      for (final p in parts)
        if (p.$2 > Duration.zero) p,
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Net workout time', style: muted),
            Text(
              formatDuration(time.net),
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text('of ${formatDuration(time.total)} at the gym', style: muted),
            if (shown.isNotEmpty) ...[
              const SizedBox(height: 14),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: 14,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 2,
                      children: [
                        for (final (_, length, color) in shown)
                          Expanded(
                            flex: length.inSeconds,
                            child: ColoredBox(color: color),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            for (final (name, length, color) in parts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(name, style: text.bodyMedium)),
                    Text(
                      length == Duration.zero ? '–' : formatDuration(length),
                      style: text.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            if (time.ratio case final ratio?) ...[
              const Divider(height: 22),
              Row(
                children: [
                  Expanded(
                    child: Text('Training : Cardio', style: text.bodyMedium),
                  ),
                  Text(
                    ratio,
                    style: text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
            if (time.rest == null) ...[
              const SizedBox(height: 8),
              Text(
                'Rest was not counted yet in this workout.',
                style: muted,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
