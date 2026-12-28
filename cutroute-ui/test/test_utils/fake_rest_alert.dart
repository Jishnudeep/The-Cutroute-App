import 'package:flutter/foundation.dart';
import 'package:cutroute/features/workouts/rest_alert.dart';

class FakeRestAlert implements RestAlert {
  final ValueNotifier<bool> permissionHint = ValueNotifier<bool>(false);
  final List<String> calls = [];
  final List<DateTime> scheduled = [];
  final List<DateTime> finished = [];
  int alertNowCount = 0;
  int cancelCount = 0;
  int refreshPermissionStatusCount = 0;
  int openNotificationSettingsCount = 0;
  int dismissPermissionHintCount = 0;

  bool throwOnSchedule = false;
  bool throwOnAlertNow = false;
  bool throwOnCountdownFinished = false;
  bool throwOnCancel = false;

  void reset() {
    calls.clear();
    scheduled.clear();
    finished.clear();
    alertNowCount = 0;
    cancelCount = 0;
    refreshPermissionStatusCount = 0;
    openNotificationSettingsCount = 0;
    dismissPermissionHintCount = 0;
  }

  @override
  ValueListenable<bool> get shouldShowPermissionHint => permissionHint;

  @override
  void schedule(DateTime endsAt) {
    calls.add('schedule');
    scheduled.add(endsAt);
    if (throwOnSchedule) {
      throw StateError('schedule failed');
    }
  }

  @override
  void alertNow() {
    calls.add('alertNow');
    alertNowCount++;
    if (throwOnAlertNow) {
      throw StateError('alertNow failed');
    }
  }

  @override
  void countdownFinished(DateTime endsAt) {
    calls.add('countdownFinished');
    finished.add(endsAt);
    if (throwOnCountdownFinished) {
      throw StateError('countdownFinished failed');
    }
  }

  @override
  void cancel() {
    calls.add('cancel');
    cancelCount++;
    if (throwOnCancel) {
      throw StateError('cancel failed');
    }
  }

  @override
  void refreshPermissionStatus() {
    calls.add('refreshPermissionStatus');
    refreshPermissionStatusCount++;
  }

  @override
  void openNotificationSettings() {
    calls.add('openNotificationSettings');
    openNotificationSettingsCount++;
  }

  @override
  void dismissPermissionHint() {
    calls.add('dismissPermissionHint');
    dismissPermissionHintCount++;
    permissionHint.value = false;
  }
}
