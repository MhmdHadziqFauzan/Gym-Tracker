import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Rest timer alerts outside the app (spec 8.2): a silent countdown
/// notification while resting and an alert at `endsAt`. The in-app timer
/// works without them, so every failure here is ignored.
abstract interface class RestAlerts {
  Future<void> start({required DateTime endsAt, required String next});
  Future<void> cancel();
}

/// Does nothing (tests, platforms without notifications).
class NoRestAlerts implements RestAlerts {
  const NoRestAlerts();

  @override
  Future<void> start({required DateTime endsAt, required String next}) async {}

  @override
  Future<void> cancel() async {}
}

class LocalRestAlerts implements RestAlerts {
  LocalRestAlerts(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;
  Future<bool>? _ready;

  static const _countdownId = 1;
  static const _doneId = 2;

  static const _done = AndroidNotificationDetails(
    'rest_done',
    'Istirahat selesai',
    channelDescription: 'Pemberitahuan saat waktu istirahat habis',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.alarm,
  );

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
      final remaining = endsAt.difference(DateTime.now());
      await _plugin.show(
        id: _countdownId,
        title: 'Istirahat',
        body: 'Berikutnya: $next',
        notificationDetails: NotificationDetails(
          // Silent countdown in the shade, gone when the rest is over.
          android: AndroidNotificationDetails(
            'rest_countdown',
            'Timer istirahat',
            channelDescription: 'Hitung mundur istirahat antar set',
            importance: Importance.low,
            priority: Priority.low,
            playSound: false,
            enableVibration: false,
            onlyAlertOnce: true,
            usesChronometer: true,
            chronometerCountDown: true,
            when: endsAt.millisecondsSinceEpoch,
            timeoutAfter: remaining.inMilliseconds.clamp(1, 1 << 31),
            category: AndroidNotificationCategory.stopwatch,
          ),
        ),
      );
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final exact = await android?.canScheduleExactNotifications() ?? false;
      await _plugin.zonedSchedule(
        id: _doneId,
        title: 'Istirahat selesai',
        body: 'Waktunya lanjut: $next',
        scheduledDate: tz.TZDateTime.from(endsAt, tz.UTC),
        notificationDetails: const NotificationDetails(android: _done),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } on Object catch (e) {
      debugPrint('Rest alert not scheduled: $e');
    }
  }

  @override
  Future<void> cancel() async {
    if (_ready == null || !await _ready!) return;
    try {
      await _plugin.cancel(id: _countdownId);
      await _plugin.cancel(id: _doneId);
    } on Object catch (e) {
      debugPrint('Rest alert not cancelled: $e');
    }
  }
}
