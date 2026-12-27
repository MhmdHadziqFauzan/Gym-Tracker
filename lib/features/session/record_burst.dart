import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// A trophy card that drops in with a burst and leaves by itself. Never
/// blocks a tap: logging goes on underneath.
void showRecordBurst(
  BuildContext context, {
  required String title,
  required String subtitle,
}) {
  HapticFeedback.heavyImpact();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _RecordBurst(
      title: title,
      subtitle: subtitle,
      onDone: () => entry.remove(),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
}

class _RecordBurst extends StatefulWidget {
  const _RecordBurst({
    required this.title,
    required this.subtitle,
    required this.onDone,
  });

  final String title;
  final String subtitle;
  final VoidCallback onDone;

  @override
  State<_RecordBurst> createState() => _RecordBurstState();
}

class _RecordBurstState extends State<_RecordBurst>
    with SingleTickerProviderStateMixin {
  late final _c =
      AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 2800),
        )
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) widget.onDone();
        })
        ..forward();

  @override
  void initState() {
    super.initState();
    _c;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final reduced = Motion.reduced(context);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = _c.value;
          final enter = reduced
              ? 1.0
              : Curves.easeOutBack.transform((t / 0.16).clamp(0, 1));
          final leave = Curves.easeIn.transform(
            ((t - 0.88) / 0.12).clamp(0, 1),
          );
          return Stack(
            children: [
              if (!reduced)
                Positioned.fill(child: CustomPaint(painter: _Confetti(t))),
              Align(
                alignment: const Alignment(0, -0.55),
                child: Opacity(
                  opacity: 1 - leave,
                  child: Transform.translate(
                    offset: Offset(0, -80 * (1 - enter) - 30 * leave),
                    child: Transform.scale(
                      scale: 0.8 + 0.2 * enter,
                      child: child,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
        child: Material(
          type: MaterialType.transparency,
          child: Semantics(
            liveRegion: true,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 32),
              padding: const EdgeInsets.fromLTRB(18, 16, 24, 16),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(26),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.45),
                    blurRadius: 40,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.emoji_events_rounded,
                    size: 42,
                    color: AppColors.onPrimary,
                  ),
                  const SizedBox(width: 14),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: text.headlineSmall?.copyWith(
                            color: AppColors.onPrimary,
                          ),
                        ),
                        Text(
                          widget.subtitle,
                          style: text.bodyMedium?.copyWith(
                            color: AppColors.onPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Confetti extends CustomPainter {
  _Confetti(this.t);

  final double t;
  static const _colors = [
    AppColors.primary,
    AppColors.primaryDim,
    AppColors.onSurface,
    RecoveryColors.tired,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(11);
    final origin = Offset(size.width / 2, size.height * 0.24);
    final s = t * 2.8; // seconds
    for (var i = 0; i < 70; i++) {
      final a = rnd.nextDouble() * 2 * math.pi;
      final speed = 180 + rnd.nextDouble() * 420;
      final spin = (rnd.nextDouble() - 0.5) * 14;
      final w = 5 + rnd.nextDouble() * 6;
      final color = _colors[i % _colors.length];
      // Drag slows the burst, gravity takes over.
      final d = speed * (1 - math.exp(-2.6 * s)) / 2.6;
      final p =
          origin +
          Offset(math.cos(a) * d, math.sin(a) * d - 40 * s + 190 * s * s);
      canvas
        ..save()
        ..translate(p.dx, p.dy)
        ..rotate(spin * s)
        ..scale(1, math.cos(spin * s * 1.4).abs().clamp(0.15, 1))
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.6),
            const Radius.circular(2),
          ),
          Paint()..color = color.withValues(alpha: (1.4 - t * 1.4).clamp(0, 1)),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.t != t;
}
