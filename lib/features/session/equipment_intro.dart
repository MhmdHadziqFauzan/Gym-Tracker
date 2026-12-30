import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/catalog.dart';

/// Equipment change animation (spec 8.1):
/// 1. the equipment art appears in the middle, growing and fading in, as if
///    coming towards the screen;
/// 2. it shrinks and moves into the header next to the equipment name;
/// 3. the body (exercise options and inputs) slides in.
///
/// About 1.15 s in total. A tap skips it. With "reduce motion" on, the body
/// is shown at once. The art is never in the way of the inputs: they only
/// become visible once it has left the middle.
class EquipmentIntro extends StatefulWidget {
  const EquipmentIntro({
    super.key,
    required this.equipment,
    required this.subtitle,
    required this.onBack,
    required this.body,
    this.trailing,
    this.animate = true,
  });

  /// False when returning to a machine that was already open.
  final bool animate;

  final Equipment equipment;
  final String subtitle;
  final VoidCallback onBack;
  final Widget body;

  /// Next to the name in the header, at most [trailingSize] wide.
  final Widget? trailing;

  static const headerHeight = 84.0;
  static const trailingSize = 48.0;
  static const _artSize = 60.0;

  @override
  State<EquipmentIntro> createState() => _EquipmentIntroState();
}

class _EquipmentIntroState extends State<EquipmentIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );
  late final Animation<double> _appear = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.38, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _move = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.5, 0.88, curve: Curves.easeInOutCubicEmphasized),
  );
  late final Animation<double> _body = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.72, 1, curve: Curves.easeOutCubic),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (!widget.animate || Motion.reduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _skip() => _controller.value = 1;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final centerSize = math.min(size.width * 0.62, 260.0);
        final from = Rect.fromCenter(
          center: Offset(size.width / 2, size.height * 0.42),
          width: centerSize,
          height: centerSize,
        );
        const to = Rect.fromLTWH(
          60,
          (EquipmentIntro.headerHeight - EquipmentIntro._artSize) / 2,
          EquipmentIntro._artSize,
          EquipmentIntro._artSize,
        );

        return AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final appear = _appear.value;
            final move = _move.value;
            final body = _body.value;
            final rect = Rect.lerp(from, to, move)!;
            final running = _controller.value < 1;

            return Stack(
              children: [
                // Body, below the header.
                Positioned.fill(
                  top: EquipmentIntro.headerHeight,
                  child: IgnorePointer(
                    ignoring: body < 0.5,
                    child: Opacity(
                      opacity: body,
                      child: Transform.translate(
                        offset: Offset(0, 28 * (1 - body)),
                        child: widget.body,
                      ),
                    ),
                  ),
                ),
                // Header: back button, then (after the art arrives) the name.
                Positioned(
                  left: 4,
                  top: 0,
                  height: EquipmentIntro.headerHeight,
                  child: Center(
                    child: IconButton(
                      onPressed: widget.onBack,
                      tooltip: 'Back to home',
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ),
                ),
                Positioned(
                  left: to.right + 14,
                  right: widget.trailing == null
                      ? 16
                      : 16 + EquipmentIntro.trailingSize + 10,
                  top: 0,
                  height: EquipmentIntro.headerHeight,
                  child: Opacity(
                    opacity: move,
                    child: Transform.translate(
                      offset: Offset(12 * (1 - move), 0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.equipment.name,
                            style: text.titleLarge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            widget.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // The travelling art.
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: appear,
                      child: Transform.scale(
                        scale: 0.55 + 0.45 * appear,
                        child: _Art(
                          asset: widget.equipment.artAsset,
                          glow: 1 - move,
                          name: widget.equipment.name,
                        ),
                      ),
                    ),
                  ),
                ),
                // Name under the big art while it is in the middle.
                if (running)
                  Positioned(
                    left: 24,
                    right: 24,
                    top: from.bottom + 16,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: appear * (1 - move),
                        child: Text(
                          widget.equipment.name,
                          textAlign: TextAlign.center,
                          style: text.headlineMedium,
                        ),
                      ),
                    ),
                  ),
                if (running)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _skip,
                    ),
                  ),
                if (widget.trailing case final trailing?)
                  Positioned(
                    right: 16,
                    top: 0,
                    height: EquipmentIntro.headerHeight,
                    child: Center(child: trailing),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _Art extends StatelessWidget {
  const _Art({required this.asset, required this.glow, required this.name});

  final String asset;

  /// 1 = full lime glow (in the middle), 0 = plain tile (in the header).
  final double glow;
  final String name;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Color.lerp(AppColors.surfaceMuted, AppColors.surfaceAlt, glow),
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(
          color: AppColors.primary.withValues(alpha: 0.28 * glow),
          blurRadius: 60 * glow,
          spreadRadius: 4 * glow,
        ),
      ],
      border: Border.all(
        color: AppColors.primary.withValues(alpha: 0.15 + 0.35 * glow),
        width: 1.5,
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: SvgPicture.asset(asset, semanticsLabel: name),
    ),
  );
}
