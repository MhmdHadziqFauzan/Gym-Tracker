/// Number and date text for the UI (English, decimal point; spec 8.2).
library;

/// `42.5`, `40`, `4,250`.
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
    (_) => ',',
  );
  final result = parts.length > 1 ? '$whole.${parts[1]}' : whole;
  return negative ? '-$result' : result;
}

/// `42.5 kg`.
String formatKg(num value) => '${formatNumber(value)} kg';

/// Accepts `42.5` and `42,5` (spec 8.2). `null` when not a number.
double? parseNumber(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _weekdaysShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// `December 23`.
String formatDayMonth(DateTime date) =>
    '${_months[date.month - 1]} ${date.day}';

/// `Mon` .. `Sun` for [DateTime.weekday] 1..7.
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

const _weekdaysLong = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// `Thursday, December 24, 2026`.
String formatLongDate(DateTime date) =>
    '${_weekdaysLong[date.weekday - 1]}, ${formatDayMonth(date)}, ${date.year}';

/// `December 2026`.
String formatMonthYear(DateTime date) =>
    '${_months[date.month - 1]} ${date.year}';

/// `Thu, Dec 24`.
String formatShortDate(DateTime date) =>
    '${weekdayShort(date.weekday)}, ${monthShort(date.month)} ${date.day}';

/// Running time: `4:05`, `1:04:05`.
String formatClock(Duration time) {
  String two(int n) => (n % 60).toString().padLeft(2, '0');
  final h = time.inHours, m = time.inMinutes;
  return h > 0
      ? '$h:${two(m)}:${two(time.inSeconds)}'
      : '$m:${two(time.inSeconds)}';
}

/// Length of time in words: `45 s`, `25 min`, `1 h 5 min`.
String formatDuration(Duration time) {
  if (time.inSeconds < 60) return '${time.inSeconds} s';
  final minutes = (time.inSeconds / 60).round();
  final h = minutes ~/ 60, m = minutes % 60;
  return [if (h > 0) '$h h', if (m > 0) '$m min'].join(' ');
}

/// Running time in full: `00 : 04 : 38`.
String formatLongClock(Duration time) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(time.inHours)} : ${two(time.inMinutes % 60)} : '
      '${two(time.inSeconds % 60)}';
}

/// `1 set`, `3 sets`, `2 exercises`; [many] for irregular plurals.
String plural(int count, String one, [String? many]) =>
    '$count ${count == 1 ? one : many ?? '${one}s'}';

/// `Jan` .. `Dec` for month 1..12.
String monthShort(int month) => _months[month - 1].substring(0, 3);

/// `08:05` (24-hour).
String formatTime(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

/// `+0.4` / `−1.2` / `0`, one decimal, with a real minus sign.
String formatSignedKg(double value) {
  final rounded = (value * 10).round() / 10;
  if (rounded == 0) return '0';
  final text = formatNumber(rounded.abs(), maxDecimals: 1);
  return rounded > 0 ? '+$text' : '\u2212$text';
}
