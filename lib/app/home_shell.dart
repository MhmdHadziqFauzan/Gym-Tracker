import 'dart:ui';

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/session/opened_by_alert.dart';
import '../features/session/rest_bubble.dart';
import 'router.dart';
import 'theme.dart';

/// Bottom navigation shared by the main tabs: a floating glass bar whose lime
/// pill springs to the chosen tab. Pages slide in from the side of the tab.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static const _tabs = [
    (Routes.today, Icons.today_rounded, 'Today'),
    (Routes.history, Icons.history_rounded, 'History'),
    (Routes.progress, Icons.insights_rounded, 'Progress'),
    (Routes.bodyWeight, Icons.monitor_weight_outlined, 'Weight'),
    (Routes.catalog, Icons.fitness_center_rounded, 'Catalog'),
  ];

  /// Room lists leave at the bottom so the last item clears the bar.
  static double bottomInset(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + 24;

  static int indexOf(String location) => _tabs
      .lastIndexWhere((t) => location.startsWith(t.$1))
      .clamp(0, _tabs.length - 1);

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBody: true,
    body: OpenedByAlert(child: child),
    floatingActionButton: const RestBubble(),
    bottomNavigationBar: _GlassNav(
      index: indexOf(location),
      onSelect: (i) => context.go(_tabs[i].$1),
    ),
  );
}

class _GlassNav extends StatefulWidget {
  const _GlassNav({required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  @override
  State<_GlassNav> createState() => _GlassNavState();
}

class _GlassNavState extends State<_GlassNav>
    with SingleTickerProviderStateMixin {
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );

  @override
  void didUpdateWidget(_GlassNav old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    final to = widget.index.toDouble();
    if (Motion.reduced(context)) {
      _position.value = to;
    } else {
      _position.animateWith(
        SpringSimulation(
          Motion.spring,
          _position.value,
          to,
          _position.velocity,
          snapToEnd: true,
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const tabs = HomeShell._tabs;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              height: 66,
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt.withValues(alpha: 0.86),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: const Color(0xFF2F3540)),
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final w = box.maxWidth / tabs.length;
                  return AnimatedBuilder(
                    animation: _position,
                    builder: (context, _) {
                      // The pill stretches while it travels.
                      final off = (_position.value - widget.index).abs();
                      final stretch = 1 + off.clamp(0, 1) * 0.35;
                      return Stack(
                        children: [
                          Positioned(
                            left:
                                w * (_position.value + 0.5) -
                                (w - 12) * stretch / 2,
                            top: 6,
                            bottom: 6,
                            width: (w - 12) * stretch,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.3,
                                    ),
                                    blurRadius: 16,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              for (final (i, (_, icon, label)) in tabs.indexed)
                                Expanded(
                                  child: _NavItem(
                                    icon: icon,
                                    label: label,
                                    style: text.labelSmall!,
                                    // 1 under the pill, 0 away from it.
                                    active: (1 - (_position.value - i).abs())
                                        .clamp(0.0, 1.0),
                                    selected: i == widget.index,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      widget.onSelect(i);
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.style,
    required this.active,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final TextStyle style;
  final double active;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(
      AppColors.onSurfaceVariant,
      AppColors.onPrimary,
      active,
    )!;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.translate(
              offset: Offset(0, -1.5 * active),
              child: Transform.scale(
                scale: 1 + 0.12 * active,
                child: Icon(icon, size: 23, color: color),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              child: Text(
                label,
                maxLines: 1,
                style: style.copyWith(
                  color: color,
                  fontWeight: active > 0.5 ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
