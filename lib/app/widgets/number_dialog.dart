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
  final controller = TextEditingController(text: formatNumber(initial));
  final value = await showDialog<double>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.surfaceAlt,
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(suffixText: suffix, helperText: helper),
        onSubmitted: (t) => Navigator.pop(context, parseNumber(t)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, parseNumber(controller.text)),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  controller.dispose();
  return value != null && value >= min && value <= max ? value : null;
}
