import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Text whose digits roll to their new value like an odometer: up when the
/// digit grows, down when it shrinks.
class RollingNumber extends StatelessWidget {
  const RollingNumber(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final style = (this.style ?? DefaultTextStyle.of(context).style).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final chars = text.characters.toList();
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, c) in chars.indexed)
            // Keyed from the right, so 95 → 100 keeps the ones in place.
            _Glyph(c, key: ValueKey(chars.length - i), style: style),
        ],
      ),
    );
  }
}

class _Glyph extends StatefulWidget {
  const _Glyph(this.char, {super.key, required this.style});

  final String char;
  final TextStyle style;

  @override
  State<_Glyph> createState() => _GlyphState();
}

class _GlyphState extends State<_Glyph> {
  bool _up = true;

  @override
  void didUpdateWidget(_Glyph old) {
    super.didUpdateWidget(old);
    final a = int.tryParse(old.char), b = int.tryParse(widget.char);
    if (a != null && b != null && a != b) _up = b > a;
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSwitcher(
      duration: Motion.reduced(context) ? Duration.zero : Motion.normal,
      transitionBuilder: (child, a) {
        final entering = child.key == ValueKey(widget.char);
        final from = entering == _up ? 1.0 : -1.0;
        return SlideTransition(
          position: Tween(
            begin: Offset(0, from),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeOutBack)).animate(a),
          child: FadeTransition(
            opacity: a.drive(CurveTween(curve: const Interval(0, 0.6))),
            child: child,
          ),
        );
      },
      child: Text(widget.char, key: ValueKey(widget.char), style: widget.style),
    ),
  );
}

/// Counts from 0 to [value] once it appears, then between values.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, required this.format, this.style});

  final double value;
  final String Function(double value) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: Motion.reduced(context) ? Duration.zero : Motion.slow * 2.2,
    curve: Curves.easeOutQuart,
    builder: (context, v, _) => Text(
      format(v),
      maxLines: 1,
      style: style?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}
