import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/session.dart';

/// Seconds added by "+30 s", in the app and on the countdown notification
/// (`RestService.ADD_SECONDS`).
const restAddSeconds = 30;

/// Rest timer alerts outside the app (spec 8.2): a silent countdown while
/// resting (a Live Update on Android 16+, so it sits in the status bar chip
/// or the phone's "island") and an alert at `endsAt`. The in-app timer works
/// without them, so every failure here is ignored.
abstract interface class RestAlerts {
  /// Called when a button on the countdown changed the rest: its new end, or
  /// `null` when it was skipped. The notification is already up to date.
  void listen(ValueChanged<DateTime?> onChanged);

  /// Weekly gym reminders; no weekdays = none.
  Future<void> setReminder(GymReminder reminder);

  Future<void> start({required DateTime endsAt, required String next});
  Future<void> cancel();

  /// Whether the phone lets the app run in the background (left out of
  /// battery optimisation).
  Future<bool> background();

  /// Whether the countdown may show in the status bar (Android 16+), which is
  /// also what "islands" of phone makers can use; `null` on older phones.
  Future<bool?> statusBar();

  /// Whether "Rest over" was tapped to get here. True once per tap.
  Future<bool> openedByAlert();

  /// Open the phone's own page for a permission.
  Future<void> openAccess(RestAccessPage page);

  /// Whether to explain the permission now: once per install.
  Future<bool> firstAsk();

  /// How the last rest was announced, in words; `null` when unknown.
  Future<String?> lastAlert();
}

enum RestAccessPage { allowBackground, statusBar, appInfo }

/// Does nothing (tests, platforms without notifications).
class NoRestAlerts implements RestAlerts {
  const NoRestAlerts();

  @override
  void listen(ValueChanged<DateTime?> onChanged) {}

  @override
  Future<void> setReminder(GymReminder reminder) async {}

  @override
  Future<void> start({required DateTime endsAt, required String next}) async {}

  @override
  Future<void> cancel() async {}

  @override
  Future<bool> background() async => true;

  @override
  Future<bool?> statusBar() async => null;

  @override
  Future<bool> openedByAlert() async => false;

  @override
  Future<void> openAccess(RestAccessPage page) async {}

  @override
  Future<bool> firstAsk() async => false;

  @override
  Future<String?> lastAlert() async => null;
}

/// The rest runs in a native foreground service (`RestService.kt`), so it also
/// alerts while another app is open; the reminders use the plugin.
class LocalRestAlerts implements RestAlerts {
  LocalRestAlerts(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;
  Future<bool>? _ready;

  static const _service = MethodChannel('gymtracker/rest');

  /// + weekday 1..7.
  static const _reminderId = 10;

  @override
  void listen(ValueChanged<DateTime?> onChanged) =>
      _service.setMethodCallHandler((call) async {
        if (call.method != 'changed') return;
        final endsAt = call.arguments as int?;
        onChanged(
          endsAt == null ? null : DateTime.fromMillisecondsSinceEpoch(endsAt),
        );
      });

  Future<bool> _init() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(
            '@mipmap/ic_launcher_foreground',
          ),
        ),
      );
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      // Android 13+ asks once; a "no" only turns the alerts off.
      await android?.requestNotificationsPermission();
      return true;
    } on Object catch (e) {
      debugPrint('Rest alerts unavailable: $e');
      return false;
    }
  }

  @override
  Future<void> start({required DateTime endsAt, required String next}) async {
    if (!await (_ready ??= _init())) return;
    try {
      await _service.invokeMethod<void>('start', {
        'endsAt': endsAt.millisecondsSinceEpoch,
        'next': next,
      });
    } on Object catch (e) {
      debugPrint('Rest alert not started: $e');
    }
  }

  @override
  Future<bool> background() async {
    try {
      final now = await _service.invokeMapMethod<String, bool>('access');
      return now?['background'] ?? false;
    } on Object catch (e) {
      debugPrint('Rest access unknown: $e');
      return false;
    }
  }

  @override
  Future<bool?> statusBar() async {
    try {
      final now = await _service.invokeMapMethod<String, bool>('access');
      return now?['statusBar'];
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> openedByAlert() async {
    try {
      return await _service.invokeMethod<bool>('openedByAlert') ?? false;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> openAccess(RestAccessPage page) async {
    try {
      await _service.invokeMethod<void>(page.name);
    } on Object catch (e) {
      debugPrint('${page.name} not opened: $e');
    }
  }

  @override
  Future<bool> firstAsk() async {
    try {
      return await _service.invokeMethod<bool>('firstAsk') ?? false;
    } on Object {
      return false;
    }
  }

  @override
  Future<String?> lastAlert() async {
    try {
      // "sent 0" (RestService.kt).
      final last = await _service.invokeMethod<String>('lastAlert');
      final [what, late] = last?.split(' ') ?? const ['', '0'];
      final words = switch (what) {
        'sent' => 'sent while another app was open',
        'open' => 'sent while Gym Tracker was open',
        'screen' => 'sent while the phone was locked',
        _ => null,
      };
      if (words == null) return null;
      final seconds = int.tryParse(late) ?? 0;
      return seconds < 2 ? words : '$words, $seconds s late';
    } on Object catch (e) {
      debugPrint('Last rest alert unknown: $e');
      return null;
    }
  }

  /// Next time it is [hour]:[minute] on [weekday], after [now].
  static DateTime nextOn(DateTime now, int weekday, int hour, int minute) {
    var day = (weekday - now.weekday) % 7;
    var at = DateTime(now.year, now.month, now.day + day, hour, minute);
    if (!at.isAfter(now)) {
      day += 7;
      at = DateTime(now.year, now.month, now.day + day, hour, minute);
    }
    return at;
  }

  @override
  Future<void> setReminder(GymReminder reminder) async {
    if (!await (_ready ??= _init())) return;
    try {
      for (var d = 1; d <= 7; d++) {
        final id = _reminderId + d;
        if (!reminder.weekdays.contains(d)) {
          await _plugin.cancel(id: id);
          continue;
        }
        await _plugin.zonedSchedule(
          id: id,
          title: 'Gym time',
          body: 'Your workout is ready when you are.',
          scheduledDate: tz.TZDateTime.from(
            nextOn(DateTime.now(), d, reminder.hour, reminder.minute),
            tz.UTC,
          ),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'gym_reminder',
              'Gym reminder',
              channelDescription: 'Reminds you on your training days',
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    } on Object catch (e) {
      debugPrint('Reminder not scheduled: $e');
    }
  }

  @override
  Future<void> cancel() async {
    // Also for a rest from before the app was restarted.
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _service.invokeMethod<void>('stop');
    } on Object catch (e) {
      debugPrint('Rest alert not cancelled: $e');
    }
  }
}
