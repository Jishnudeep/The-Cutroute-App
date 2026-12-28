import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:vibration/vibration.dart';

import '../../core/utils/consent_store.dart';

abstract interface class RestAlert {
  /// True when the notification-off hint should be offered to the user.
  ValueListenable<bool> get shouldShowPermissionHint;

  void schedule(DateTime endsAt);
  void alertNow();
  void countdownFinished(DateTime endsAt);
  void cancel();

  /// Re-checks notification permission when returning from system settings.
  void refreshPermissionStatus();

  /// Opens the app's notification settings page.
  void openNotificationSettings();

  /// Dismisses the permission hint permanently.
  void dismissPermissionHint();
}

class _AlwaysFalseListenable implements ValueListenable<bool> {
  const _AlwaysFalseListenable();

  @override
  bool get value => false;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

class NoRestAlert implements RestAlert {
  const NoRestAlert();

  @override
  ValueListenable<bool> get shouldShowPermissionHint =>
      const _AlwaysFalseListenable();

  @override
  void schedule(DateTime endsAt) {}

  @override
  void alertNow() {}

  @override
  void countdownFinished(DateTime endsAt) {}

  @override
  void cancel() {}

  @override
  void refreshPermissionStatus() {}

  @override
  void openNotificationSettings() {}

  @override
  void dismissPermissionHint() {}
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

  static const String permissionAskedKey = 'rest_alert_permission_asked';
  static const String hintDismissedKey = 'rest_alert_hint_dismissed';

  // Late countdown ticks (for example after the Dart timer pauses) should not
  // buzz long after rest already ended.
  static const Duration maxLateVibration = Duration(seconds: 5);

  static const List<int> _vibrationPatternList = [0, 500, 200, 500, 200, 800];
  static final Int64List _vibrationPattern = Int64List.fromList(
    _vibrationPatternList,
  );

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
  final ConsentStore _askedStore;
  final ConsentStore _dismissedStore;
  final AppLifecycleState? Function() _lifecycleState;

  final ValueNotifier<bool> _shouldShowHint = ValueNotifier<bool>(false);

  bool _initialized = false;
  Future<bool>? _initInFlight;
  bool _disposed = false;
  int _latestOp = 0;
  DateTime? _pendingEndsAt;
  Future<void> _queue = Future<void>.value();

  bool _asked = false;
  bool _dismissed = false;
  bool _permissionRequestInFlight = false;
  int _hintCheckSeq = 0;

  LocalNotificationRestAlert({
    FlutterLocalNotificationsPlugin? plugin,
    DateTime Function()? now,
    ConsentStore? askedStore,
    ConsentStore? dismissedStore,
    AppLifecycleState? Function()? lifecycleState,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _now = now ?? DateTime.now,
       _askedStore =
           askedStore ??
           SecureConsentStore(
             storageKey: permissionAskedKey,
             logLabel: 'rest alert permission asked',
           ),
       _dismissedStore =
           dismissedStore ??
           SecureConsentStore(
             storageKey: hintDismissedKey,
             logLabel: 'rest alert hint dismissed',
           ),
       _lifecycleState =
           lifecycleState ?? (() => WidgetsBinding.instance.lifecycleState);

  @override
  ValueListenable<bool> get shouldShowPermissionHint => _shouldShowHint;

  bool get _isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _isAppOpen {
    final state = _lifecycleState();
    return state == null || state == AppLifecycleState.resumed;
  }

  bool _isOnTime(DateTime endsAt) =>
      _now().difference(endsAt) <= maxLateVibration;

  @override
  void schedule(DateTime endsAt) {
    if (_disposed) return;
    final op = ++_latestOp;
    _pendingEndsAt = endsAt;
    _enqueue(() => _runSchedule(op, endsAt));
    unawaited(_maybeRequestPermissionOnce(op, endsAt));
  }

  @override
  void alertNow() {
    if (_disposed) return;
    final op = ++_latestOp;
    _pendingEndsAt = null;
    _enqueue(() => _runShowNow(op));
  }

  @override
  void countdownFinished(DateTime endsAt) {
    if (_disposed) return;
    final op = _latestOp;
    final expectedEndsAt = _pendingEndsAt;
    if (expectedEndsAt != null && expectedEndsAt != endsAt) return;
    if (expectedEndsAt == null && op != 0) return;
    _enqueue(() => _runCountdownFinished(op, endsAt));
  }

  @override
  void cancel() {
    if (_disposed) return;
    final op = ++_latestOp;
    _pendingEndsAt = null;
    _enqueue(() => _runCancel(op));
  }

  @override
  void refreshPermissionStatus() {
    if (_disposed || !_isSupportedPlatform) return;
    final seq = ++_hintCheckSeq;
    unawaited(_runRefreshPermissionStatus(seq));
  }

  @override
  void openNotificationSettings() {
    if (_disposed || !_isSupportedPlatform) return;
    unawaited(_runOpenNotificationSettings());
  }

  @override
  void dismissPermissionHint() {
    if (_disposed) return;
    _dismissed = true;
    _hintCheckSeq++;
    _setShowHint(false);
    unawaited(_writeFlag(_dismissedStore, 'hint dismissed'));
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _shouldShowHint.dispose();
  }

  void _setShowHint(bool value) {
    if (_disposed) return;
    if (_shouldShowHint.value != value) {
      _shouldShowHint.value = value;
    }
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

  Future<bool> _ensureInitialized() {
    if (_initialized) return Future<bool>.value(true);
    final existing = _initInFlight;
    if (existing != null) return existing;
    final future = _doInitialize();
    _initInFlight = future;
    return future;
  }

  Future<bool> _doInitialize() async {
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
    } finally {
      _initInFlight = null;
    }
  }

  Future<bool?> _readFlag(ConsentStore store, String label) async {
    try {
      return await store.hasAccepted();
    } catch (e) {
      debugPrint('RestAlert failed to read $label: ${e.runtimeType}');
      return null;
    }
  }

  Future<void> _writeFlag(ConsentStore store, String label) async {
    try {
      await store.markAccepted();
    } catch (e) {
      debugPrint('RestAlert failed to write $label: ${e.runtimeType}');
    }
  }

  Future<bool?> _areNotificationsEnabled() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        if (android == null) return null;
        return await android.areNotificationsEnabled();
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        if (ios == null) return null;
        final options = await ios.checkPermissions();
        return options?.isEnabled;
      }
      return null;
    } catch (e) {
      debugPrint(
        'RestAlert notification status check failed: ${e.runtimeType}',
      );
      return null;
    }
  }

  Future<bool?> _canScheduleExactNotifications() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return null;
      return await android.canScheduleExactNotifications();
    } catch (e) {
      debugPrint(
        'RestAlert canScheduleExactNotifications failed: ${e.runtimeType}',
      );
      return null;
    }
  }

  Future<bool?> _requestNotificationPermission() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        if (android == null) return null;
        return await android.requestNotificationsPermission();
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        if (ios == null) return null;
        return await ios.requestPermissions(alert: true, sound: true);
      }
      return null;
    } catch (e) {
      debugPrint('RestAlert permission request failed: ${e.runtimeType}');
      return null;
    }
  }

  Future<AndroidScheduleMode> _selectScheduleMode() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return AndroidScheduleMode.alarmClock;
    }
    final canExact = await _canScheduleExactNotifications();
    return canExact == false
        ? AndroidScheduleMode.inexactAllowWhileIdle
        : AndroidScheduleMode.alarmClock;
  }

  Future<void> _maybeRequestPermissionOnce(int op, DateTime endsAt) async {
    if (_disposed || _asked || _permissionRequestInFlight) return;
    if (!_isSupportedPlatform) return;
    _permissionRequestInFlight = true;
    var promptAttempted = false;
    try {
      final alreadyAsked = await _readFlag(_askedStore, 'permission asked');
      if (alreadyAsked == null || _disposed) return;
      if (alreadyAsked) {
        _asked = true;
        return;
      }
      if (!await _ensureInitialized()) return;
      if (_disposed) return;

      // Persist before showing the dialog so killing the app mid-prompt never re-asks.
      promptAttempted = true;
      _asked = true;
      await _writeFlag(_askedStore, 'permission asked');
      if (_disposed) return;

      final granted = await _requestNotificationPermission();
      _permissionRequestInFlight = false;
      if (_disposed) return;

      if (granted == false) {
        await _showHintIfNotDismissed();
      } else if (granted == true) {
        _setShowHint(false);
        // iOS drops requests scheduled before authorization, so schedule again.
        if (op == _latestOp &&
            _pendingEndsAt == endsAt &&
            endsAt.isAfter(_now())) {
          _enqueue(() => _runSchedule(op, endsAt));
        }
      }
    } catch (e) {
      debugPrint('RestAlert permission flow failed: ${e.runtimeType}');
    } finally {
      _permissionRequestInFlight = false;
      if (promptAttempted) {
        _asked = true;
      }
    }
  }

  Future<void> _showHintIfNotDismissed() async {
    if (_disposed || _dismissed) return;
    final dismissed = await _readFlag(_dismissedStore, 'hint dismissed');
    if (dismissed == null || _disposed || _dismissed) return;
    if (dismissed) {
      _dismissed = true;
      _setShowHint(false);
      return;
    }
    _setShowHint(true);
  }

  Future<void> _syncHintForStatus(bool enabled) async {
    if (_disposed || !_asked || _permissionRequestInFlight || _dismissed) {
      return;
    }
    if (enabled) {
      _setShowHint(false);
    } else {
      await _showHintIfNotDismissed();
    }
  }

  Future<void> _runRefreshPermissionStatus(int seq) async {
    if (_disposed || _permissionRequestInFlight) return;
    if (!_asked) {
      final asked = await _readFlag(_askedStore, 'permission asked');
      if (asked != true || _disposed || seq != _hintCheckSeq) return;
      _asked = true;
    }
    if (_permissionRequestInFlight) return;
    if (_dismissed) {
      _setShowHint(false);
      return;
    }
    final dismissed = await _readFlag(_dismissedStore, 'hint dismissed');
    if (dismissed == null || _disposed || seq != _hintCheckSeq) return;
    if (dismissed) {
      _dismissed = true;
      _setShowHint(false);
      return;
    }
    if (!await _ensureInitialized()) return;
    if (_disposed || seq != _hintCheckSeq || _permissionRequestInFlight) {
      return;
    }
    final enabled = await _areNotificationsEnabled();
    if (enabled == null || _disposed || seq != _hintCheckSeq) return;
    if (_dismissed || _permissionRequestInFlight) return;
    _setShowHint(!enabled);
  }

  Future<void> _runOpenNotificationSettings() async {
    if (!await _ensureInitialized()) return;
    try {
      await _plugin.openAppNotificationSettings();
    } catch (e) {
      debugPrint(
        'RestAlert openAppNotificationSettings failed: ${e.runtimeType}',
      );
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

  Future<void> _vibrateSafely() async {
    try {
      await Vibration.vibrate(pattern: _vibrationPatternList, repeat: -1);
    } catch (e) {
      debugPrint('RestAlert vibrate failed: ${e.runtimeType}');
    }
  }

  Future<void> _runSchedule(int op, DateTime endsAt) async {
    if (_disposed || op != _latestOp) return;
    if (!await _ensureInitialized()) return;
    if (_disposed || op != _latestOp) return;

    await _cancelSafely();
    if (_disposed || op != _latestOp) return;

    if (!endsAt.isAfter(_now())) {
      final enabled = await _areNotificationsEnabled();
      if (_disposed || op != _latestOp) return;
      if (enabled != null) {
        unawaited(_syncHintForStatus(enabled));
      }
      if (enabled == false) {
        if (_isAppOpen && _isOnTime(endsAt)) {
          await _vibrateSafely();
        }
        return;
      }
      await _showSafely();
      return;
    }

    final scheduleMode = await _selectScheduleMode();
    if (_disposed || op != _latestOp) return;

    final scheduledDate = tz.TZDateTime.from(endsAt.toUtc(), tz.UTC);
    try {
      await _plugin.zonedSchedule(
        id: notificationId,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: _details,
        androidScheduleMode: scheduleMode,
      );
    } catch (e) {
      debugPrint('RestAlert zonedSchedule failed: ${e.runtimeType}');
    }
  }

  Future<void> _runShowNow(int op) async {
    if (_disposed || op != _latestOp) return;
    if (!await _ensureInitialized()) return;
    if (_disposed || op != _latestOp) return;

    await _cancelSafely();
    if (_disposed || op != _latestOp) return;

    final enabled = await _areNotificationsEnabled();
    if (_disposed || op != _latestOp) return;
    if (enabled != null) {
      unawaited(_syncHintForStatus(enabled));
    }
    if (enabled == false) {
      if (_isAppOpen) {
        await _vibrateSafely();
      }
      return;
    }
    await _showSafely();
  }

  Future<void> _runCountdownFinished(int op, DateTime endsAt) async {
    if (_disposed || op != _latestOp) return;
    if (_pendingEndsAt != null && _pendingEndsAt != endsAt) return;
    if (!_isAppOpen || !_isOnTime(endsAt)) return;
    if (!await _ensureInitialized()) return;
    if (_disposed || op != _latestOp) return;
    if (_pendingEndsAt != null && _pendingEndsAt != endsAt) return;

    final enabled = await _areNotificationsEnabled();
    if (_disposed || op != _latestOp) return;
    if (_pendingEndsAt != null && _pendingEndsAt != endsAt) return;
    if (enabled != null) {
      unawaited(_syncHintForStatus(enabled));
    }

    if (enabled == false) {
      if (_isAppOpen && _isOnTime(endsAt)) {
        await _vibrateSafely();
      }
      if (op == _latestOp && _pendingEndsAt == endsAt) {
        _pendingEndsAt = null;
      }
      return;
    }

    if (defaultTargetPlatform != TargetPlatform.android) return;
    final canExact = await _canScheduleExactNotifications();
    if (_disposed || op != _latestOp) return;
    if (_pendingEndsAt != null && _pendingEndsAt != endsAt) return;

    if (canExact == false) {
      if (!_isAppOpen || !_isOnTime(endsAt)) return;
      await _vibrateSafely();
      // Recheck after awaiting vibration so a newer rest is never cancelled.
      if (_disposed || op != _latestOp) return;
      if (_pendingEndsAt != null && _pendingEndsAt != endsAt) return;
      await _cancelSafely();
      if (op == _latestOp && _pendingEndsAt == endsAt) {
        _pendingEndsAt = null;
      }
    }
  }

  Future<void> _runCancel(int op) async {
    if (_disposed || op != _latestOp) return;
    if (!await _ensureInitialized()) return;
    if (_disposed || op != _latestOp) return;

    await _cancelSafely();
  }
}

final restAlertPermissionAskedStoreProvider = Provider<ConsentStore>((ref) {
  return SecureConsentStore(
    storageKey: LocalNotificationRestAlert.permissionAskedKey,
    logLabel: 'rest alert permission asked',
  );
});

final restAlertHintDismissedStoreProvider = Provider<ConsentStore>((ref) {
  return SecureConsentStore(
    storageKey: LocalNotificationRestAlert.hintDismissedKey,
    logLabel: 'rest alert hint dismissed',
  );
});

final restAlertProvider = Provider<RestAlert>((ref) {
  if (kIsWeb) return const NoRestAlert();
  return switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => () {
      final alert = LocalNotificationRestAlert(
        askedStore: ref.watch(restAlertPermissionAskedStoreProvider),
        dismissedStore: ref.watch(restAlertHintDismissedStoreProvider),
      );
      ref.onDispose(alert.dispose);
      return alert;
    }(),
    _ => const NoRestAlert(),
  };
});
