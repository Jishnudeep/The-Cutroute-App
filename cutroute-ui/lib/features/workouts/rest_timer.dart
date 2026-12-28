import 'dart:async';

import 'package:flutter/foundation.dart';

import 'rest_alert.dart';

class RestTimer {
  final DateTime Function() _now;
  final RestAlert _alert;

  DateTime? _targetTime;
  int _totalSeconds = 60;
  bool _finished = false;
  bool _disposed = false;
  Timer? _periodicTimer;
  final StreamController<int> _controller = StreamController<int>.broadcast();

  RestTimer({DateTime Function()? now, RestAlert? alert})
    : _now = now ?? DateTime.now,
      _alert = alert ?? const NoRestAlert();

  Stream<int> get stream => _controller.stream;

  int get totalSeconds => _totalSeconds;

  int get remainingSeconds {
    if (_targetTime == null) return 0;
    final diff = _targetTime!.difference(_now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  bool get isActive => _targetTime != null && remainingSeconds > 0;

  void start([int seconds = 60]) {
    if (_disposed) return;
    _totalSeconds = seconds > 0 ? seconds : 60;
    final end = _now().add(Duration(seconds: _totalSeconds));
    _targetTime = end;
    _finished = false;
    _safeAlert(() => _alert.schedule(end));
    _controller.add(remainingSeconds);
    _startPeriodic();
  }

  void add(int seconds) {
    if (_disposed) return;
    final currentTarget = _targetTime;
    if (currentTarget == null) {
      start(seconds > 0 ? seconds : 60);
      return;
    }
    final wasRunning = currentTarget.isAfter(_now());
    final newEnd = currentTarget.add(Duration(seconds: seconds));
    _targetTime = newEnd;
    final rem = remainingSeconds;
    if (rem > _totalSeconds) {
      _totalSeconds = rem;
    }
    _controller.add(rem);
    if (rem <= 0) {
      if (!_finished) {
        _finished = true;
        // Only alert if this adjustment cut short a countdown still running.
        if (wasRunning) {
          _safeAlert(_alert.alertNow);
        }
      }
      _stopPeriodic();
    } else {
      if (_finished) {
        // Re-arm a finished countdown that just received time back.
        _finished = false;
        _startPeriodic();
      }
      _safeAlert(() => _alert.schedule(newEnd));
    }
  }

  void tick() {
    if (_disposed) return;
    final end = _targetTime;
    if (end == null) {
      _stopPeriodic();
      return;
    }
    final rem = remainingSeconds;
    _controller.add(rem);
    if (rem <= 0) {
      if (!_finished) {
        _finished = true;
        _safeAlert(() => _alert.countdownFinished(end));
      }
      _stopPeriodic();
    }
  }

  void stop() {
    if (_disposed) return;
    _stopPeriodic();
    _targetTime = null;
    _finished = false;
    _safeAlert(_alert.cancel);
    _controller.add(0);
  }

  void dispose() {
    if (_disposed) return;
    stop();
    _disposed = true;
    _controller.close();
  }

  void _startPeriodic() {
    _stopPeriodic();
    _periodicTimer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void _stopPeriodic() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  void _safeAlert(void Function() call) {
    try {
      call();
    } catch (e) {
      debugPrint('RestAlert call failed: ${e.runtimeType}');
    }
  }
}
