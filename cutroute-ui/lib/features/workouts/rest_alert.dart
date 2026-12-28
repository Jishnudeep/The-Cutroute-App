import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

abstract interface class RestAlert {
  void schedule(DateTime endsAt);
  void alertNow();
  void countdownFinished(DateTime endsAt);
  void cancel();
}

class NoRestAlert implements RestAlert {
  const NoRestAlert();

  @override
  void schedule(DateTime endsAt) {}

  @override
  void alertNow() {}

  @override
  void countdownFinished(DateTime endsAt) {}

  @override
  void cancel() {}
}

class LocalNotificationRestAlert implements RestAlert {
  static const int notificationId = 1001;
  // Android freezes a channel's sound and vibration on creation; bump this id
  // to change either.
  static const String channelId = 'rest_timer_v1';
  static const String channelName = 'Rest timer';
  static const String channelDescription =
      'Alerts you when rest between sets ends.';
  static const String title = 'Rest done';
  static const String body = 'Back to your workout.';
  static const String soundResource = 'rest_done';
  static const String smallIcon = 'ic_rest_timer';

  static final Int64List _vibrationPattern = Int64List.fromList(const [
    0,
    500,
    200,
    500,
    200,
    800,
  ]);

  static final NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      icon: smallIcon,
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound(soundResource),
      enableVibration: true,
      vibrationPattern: _vibrationPattern,
      audioAttributesUsage: AudioAttributesUsage.notification,
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public,
      fullScreenIntent: false,
    ),
    iOS: const DarwinNotificationDetails(
      presentAlert: true,
      presentBanner: true,
      presentSound: true,
    ),
  );

  final FlutterLocalNotificationsPlugin _plugin;
  final DateTime Function() _now;

  bool _initialized = false;
  int _latestOp = 0;
  Future<void> _queue = Future<void>.value();

  LocalNotificationRestAlert({
    FlutterLocalNotificationsPlugin? plugin,
    DateTime Function()? now,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _now = now ?? DateTime.now;

  @override
  void schedule(DateTime endsAt) {
    final op = ++_latestOp;
    _enqueue(() => _runSchedule(op, endsAt));
  }

  @override
  void alertNow() {
    final op = ++_latestOp;
    _enqueue(() => _runShowNow(op));
  }

  @override
  void countdownFinished(DateTime endsAt) {
    // RestTimer reaches zero up to 1s early due to inSeconds truncation;
    // cancelling here would silence the scheduled alarm.
  }

  @override
  void cancel() {
    final op = ++_latestOp;
    _enqueue(() => _runCancel(op));
  }

  void _enqueue(Future<void> Function() action) {
    _queue = _queue.then((_) async {
      try {
        await action();
      } catch (e) {
        debugPrint('RestAlert operation failed: ${e.runtimeType}');
      }
    });
  }

  Future<bool> _ensureInitialized() async {
    if (_initialized) return true;
    try {
      final ok = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(smallIcon),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
            defaultPresentAlert: true,
            defaultPresentBanner: true,
            defaultPresentSound: true,
          ),
        ),
      );
      // On iOS, initialize returns false when no permission prompts are requested.
      if (ok == false && defaultTargetPlatform == TargetPlatform.android) {
        debugPrint('RestAlert initialize returned false');
        return false;
      }
      _initialized = true;
      return true;
    } catch (e) {
      debugPrint('RestAlert initialize failed: ${e.runtimeType}');
      return false;
    }
  }

  Future<void> _cancelSafely() async {
    try {
      await _plugin.cancel(id: notificationId);
    } catch (e) {
      debugPrint('RestAlert cancel failed: ${e.runtimeType}');
    }
  }

  Future<void> _showSafely() async {
    try {
      await _plugin.show(
        id: notificationId,
        title: title,
        body: body,
        notificationDetails: _details,
      );
    } catch (e) {
      debugPrint('RestAlert show failed: ${e.runtimeType}');
    }
  }

  Future<void> _runSchedule(int op, DateTime endsAt) async {
    if (op != _latestOp) return;
    if (!await _ensureInitialized()) return;
    if (op != _latestOp) return;

    await _cancelSafely();
    if (op != _latestOp) return;

    if (!endsAt.isAfter(_now())) {
      await _showSafely();
      return;
    }

    final scheduledDate = tz.TZDateTime.from(endsAt.toUtc(), tz.UTC);
    try {
      await _plugin.zonedSchedule(
        id: notificationId,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.alarmClock,
      );
    } catch (e) {
      debugPrint('RestAlert zonedSchedule failed: ${e.runtimeType}');
    }
  }

  Future<void> _runShowNow(int op) async {
    if (op != _latestOp) return;
    if (!await _ensureInitialized()) return;
    if (op != _latestOp) return;

    await _cancelSafely();
    if (op != _latestOp) return;

    await _showSafely();
  }

  Future<void> _runCancel(int op) async {
    if (op != _latestOp) return;
    if (!await _ensureInitialized()) return;
    if (op != _latestOp) return;

    await _cancelSafely();
  }
}

final restAlertProvider = Provider<RestAlert>((ref) {
  if (kIsWeb) return const NoRestAlert();
  return switch (defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS => LocalNotificationRestAlert(),
    _ => const NoRestAlert(),
  };
});
