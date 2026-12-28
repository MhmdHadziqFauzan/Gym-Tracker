import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/session.dart';

/// Buttons on the countdown notification.
enum RestAction { addTime, skip }

/// Seconds added by [RestAction.addTime].
const restAddSeconds = 30;

/// Rest timer alerts outside the app (spec 8.2): a silent countdown while
/// resting (a Live Update on Android 16+, so it sits in the status bar chip
/// or the phone's "island") and an alert at `endsAt`. The in-app timer works
/// without them, so every failure here is ignored.
abstract interface class RestAlerts {
  /// Called when a button on the countdown was tapped.
  void listen(ValueChanged<RestAction> onAction);

  /// Weekly gym reminders; no weekdays = none.
  Future<void> setReminder(GymReminder reminder);

  Future<void> start({required DateTime endsAt, required String next});
  Future<void> cancel();
}

/// Does nothing (tests, platforms without notifications).
class NoRestAlerts implements RestAlerts {
  const NoRestAlerts();

  @override
  void listen(ValueChanged<RestAction> onAction) {}

  @override
  Future<void> setReminder(GymReminder reminder) async {}

  @override
  Future<void> start({required DateTime endsAt, required String next}) async {}

  @override
  Future<void> cancel() async {}
}

/// The running app listens here; the buttons arrive on another isolate.
const _portName = 'gymtracker.rest_actions';

/// A button on the countdown was tapped. Android runs this on a background
/// isolate, also while the app is open: hand it to the app, or do the work
/// here when the app is gone.
@pragma('vm:entry-point')
Future<void> onRestAction(NotificationResponse response) async {
  final action = RestAction.values.asNameMap()[response.actionId];
  if (action == null) return;
  if (IsolateNameServer.lookupPortByName(_portName) case final app?) {
    final reply = ReceivePort();
    // Another engine: only lists of simple values can be sent, no records.
    app.send([action.name, reply.sendPort]);
    try {
      await reply.first.timeout(const Duration(milliseconds: 800));
      return;
    } on TimeoutException {
      // The app was closed; its port is still registered.
    } finally {
      reply.close();
    }
  }
  final alerts = LocalRestAlerts.background();
  await alerts.cancel();
  if (action == RestAction.addTime) {
    final (:endsAt, :next) = LocalRestAlerts.decodePayload(response.payload);
    final now = DateTime.now();
    await alerts.start(
      endsAt: (endsAt.isAfter(now) ? endsAt : now).add(
        const Duration(seconds: restAddSeconds),
      ),
      next: next,
    );
  }
}

class LocalRestAlerts implements RestAlerts {
  LocalRestAlerts(this._plugin);

  /// For [onRestAction]: the app already set the plugin up and asked for
  /// permission, which needs a visible app.
  LocalRestAlerts.background() : _plugin = FlutterLocalNotificationsPlugin() {
    tzdata.initializeTimeZones();
    _ready = Future.value(true);
  }

  final FlutterLocalNotificationsPlugin _plugin;
  Future<bool>? _ready;

  static const _countdownId = 1;
  static const _doneId = 2;

  /// + weekday 1..7.
  static const _reminderId = 10;

  static const _icon = 'ic_rest_timer';

  static const _done = AndroidNotificationDetails(
    'rest_done',
    'Rest over',
    icon: _icon,
    channelDescription: 'Alerts when your rest time is up',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.alarm,
  );

  static String encodePayload(DateTime endsAt, String next) =>
      jsonEncode({'endsAt': endsAt.millisecondsSinceEpoch, 'next': next});

  static ({DateTime endsAt, String next}) decodePayload(String? payload) {
    try {
      final json = jsonDecode(payload ?? '') as Map<String, dynamic>;
      return (
        endsAt: DateTime.fromMillisecondsSinceEpoch(json['endsAt'] as int),
        next: json['next'] as String,
      );
    } on Object {
      return (endsAt: DateTime.now(), next: 'next set');
    }
  }

  ReceivePort? _port;

  @override
  void listen(ValueChanged<RestAction> onAction) {
    _port?.close();
    final port = _port = ReceivePort();
    IsolateNameServer.removePortNameMapping(_portName);
    IsolateNameServer.registerPortWithName(port.sendPort, _portName);
    port.listen((message) {
      if (message case [final String name, final SendPort reply]) {
        reply.send(true);
        if (RestAction.values.asNameMap()[name] case final action?) {
          onAction(action);
        }
      }
    });
  }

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
        onDidReceiveBackgroundNotificationResponse: onRestAction,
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
        title: 'Rest',
        body: 'Next: $next',
        payload: encodePayload(endsAt, next),
        notificationDetails: NotificationDetails(
          // Silent countdown, gone when the rest is over. As a Live Update
          // it needs: ongoing, a title, no custom view. The chip counts down
          // by itself from `when` as long as there is no short text.
          android: AndroidNotificationDetails(
            'rest_countdown',
            'Rest timer',
            channelDescription: 'Rest countdown between sets',
            icon: _icon,
            color: const Color(0xFFCCFF00),
            ongoing: true,
            autoCancel: false,
            requestPromotedOngoing: true,
            actions: [
              AndroidNotificationAction(
                RestAction.addTime.name,
                '+$restAddSeconds s',
                cancelNotification: false,
              ),
              AndroidNotificationAction(RestAction.skip.name, 'Skip rest'),
            ],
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
        title: 'Rest over',
        body: 'Time to go: $next',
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
    if (_ready == null || !await _ready!) return;
    try {
      await _plugin.cancel(id: _countdownId);
      await _plugin.cancel(id: _doneId);
    } on Object catch (e) {
      debugPrint('Rest alert not cancelled: $e');
    }
  }
}
