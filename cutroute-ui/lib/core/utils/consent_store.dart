import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class ConsentStore {
  Future<bool> hasAccepted();
  Future<void> markAccepted();
  Future<void> clear();
}

class SecureConsentStore implements ConsentStore {
  final String storageKey;
  final String logLabel;
  final FlutterSecureStorage _storage;

  SecureConsentStore({
    required this.storageKey,
    this.logLabel = 'consent',
    FlutterSecureStorage? storage,
  }) : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<bool> hasAccepted() async {
    try {
      return await _storage.read(key: storageKey) == 'true';
    } catch (e) {
      debugPrint('Failed to read $logLabel state: ${e.runtimeType}');
      return false;
    }
  }

  @override
  Future<void> markAccepted() async {
    try {
      await _storage.write(key: storageKey, value: 'true');
    } catch (e) {
      debugPrint('Failed to write $logLabel state: ${e.runtimeType}');
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: storageKey);
    } catch (e) {
      debugPrint('Failed to clear $logLabel state: ${e.runtimeType}');
    }
  }
}

class InMemoryConsentStore implements ConsentStore {
  bool _accepted;
  bool failReads;

  InMemoryConsentStore({bool accepted = false, this.failReads = false})
    : _accepted = accepted;

  @override
  Future<bool> hasAccepted() async {
    if (failReads) {
      return false;
    }
    return _accepted;
  }

  @override
  Future<void> markAccepted() async {
    _accepted = true;
  }

  @override
  Future<void> clear() async {
    _accepted = false;
  }
}
