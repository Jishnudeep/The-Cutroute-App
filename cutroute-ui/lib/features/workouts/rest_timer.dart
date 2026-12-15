import 'dart:async';
import 'package:flutter/services.dart';

class RestTimer {
  final DateTime Function() _now;
  final void Function()? _onHaptic;

  DateTime? _targetTime;
  int _totalSeconds = 60;
  bool _hapticFired = false;
  Timer? _periodicTimer;
  final StreamController<int> _controller = StreamController<int>.broadcast();

  RestTimer({DateTime Function()? now, void Function()? onHaptic})
    : _now = now ?? DateTime.now,
      _onHaptic = onHaptic;

  Stream<int> get stream => _controller.stream;

  int get totalSeconds => _totalSeconds;

  int get remainingSeconds {
    if (_targetTime == null) return 0;
    final diff = _targetTime!.difference(_now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  bool get isActive => _targetTime != null && remainingSeconds > 0;

  void start([int seconds = 60]) {
    _totalSeconds = seconds > 0 ? seconds : 60;
    _targetTime = _now().add(Duration(seconds: _totalSeconds));
    _hapticFired = false;
    _controller.add(remainingSeconds);

    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void add(int seconds) {
    if (_targetTime == null) {
      start(seconds > 0 ? seconds : 60);
      return;
    }
    _targetTime = _targetTime!.add(Duration(seconds: seconds));
    final rem = remainingSeconds;
    if (rem > _totalSeconds) {
      _totalSeconds = rem;
    }
    _controller.add(rem);
    if (rem <= 0) {
      _checkZero();
    }
  }

  void tick() {
    final rem = remainingSeconds;
    _controller.add(rem);
    if (rem <= 0) {
      _checkZero();
    }
  }

  void _checkZero() {
    if (!_hapticFired) {
      _hapticFired = true;
      if (_onHaptic != null) {
        _onHaptic();
      } else {
        HapticFeedback.heavyImpact();
      }
    }
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  void stop() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
    _targetTime = null;
    _hapticFired = false;
    _controller.add(0);
  }

  void dispose() {
    stop();
    _controller.close();
  }
}
