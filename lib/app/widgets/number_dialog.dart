import 'package:material_ui/material_ui.dart';

import '../../domain/format.dart';
import '../theme.dart';

/// Asks for a number; accepts a comma or a dot (spec 8.2). `null` when
/// cancelled or not a number within [min]..[max].
Future<double?> showNumberDialog(
  BuildContext context, {
  required String title,
  required double initial,
  String? suffix,
  String? helper,
  double min = 0,
  double max = double.infinity,
}) async {
  final value = await showDialog<double>(
    context: context,
    builder: (context) => _NumberDialog(
      title: title,
      initial: initial,
      suffix: suffix,
      helper: helper,
    ),
  );
  return value != null && value >= min && value <= max ? value : null;
}

/// Owns the controller: it has to outlive the closing animation.
class _NumberDialog extends StatefulWidget {
  const _NumberDialog({
    required this.title,
    required this.initial,
    this.suffix,
    this.helper,
  });

  final String title;
  final double initial;
  final String? suffix;
  final String? helper;

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final _controller = TextEditingController(
    text: formatNumber(widget.initial),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, parseNumber(_controller.text));

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.surfaceAlt,
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        suffixText: widget.suffix,
        helperText: widget.helper,
      ),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}
