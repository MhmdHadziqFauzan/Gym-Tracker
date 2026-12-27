/// Body weight, one entry per day (spec 5.2 `body_weight/{YYYY-MM-DD}`).
class BodyWeightEntry {
  const BodyWeightEntry({required this.date, required this.weightKg});

  /// `YYYY-MM-DD`, also the document ID.
  final String date;
  final double weightKg;

  /// Steps of the weight input (kg).
  static const step = 0.1;

  /// Rounded to one decimal, the precision of a bathroom scale.
  static double round(double kg) => (kg * 10).round() / 10;
}
