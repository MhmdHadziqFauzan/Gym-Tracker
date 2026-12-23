/// Indonesian number and date text (spec 8.2: decimal comma).
library;

/// `42,5`, `40`, `4.250`.
String formatNumber(num value, {int maxDecimals = 2}) {
  final negative = value < 0;
  var text = value.abs().toStringAsFixed(maxDecimals);
  if (text.contains('.')) {
    text = text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
  final parts = text.split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  final result = parts.length > 1 ? '$whole,${parts[1]}' : whole;
  return negative ? '-$result' : result;
}

/// `42,5 kg`.
String formatKg(num value) => '${formatNumber(value)} kg';

/// Accepts `42,5` and `42.5` (spec 8.2). `null` when not a number.
double? parseNumber(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

const _months = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

const _weekdaysShort = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

/// `23 Desember`.
String formatDayMonth(DateTime date) =>
    '${date.day} ${_months[date.month - 1]}';

/// `Sen` .. `Min` for [DateTime.weekday] 1..7.
String weekdayShort(int weekday) => _weekdaysShort[weekday - 1];

/// `YYYY-MM-DD` in the device time zone.
String formatIsoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Parses `YYYY-MM-DD` as a local date.
DateTime parseIsoDate(String text) {
  final p = text.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// Midnight of the Monday of [date]'s week.
DateTime mondayOf(DateTime date) =>
    DateTime(date.year, date.month, date.day - (date.weekday - 1));
