import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class PhotoConsentStore {
  Future<bool> hasAccepted();
  Future<void> markAccepted();
  Future<void> clear();
}

class SecurePhotoConsentStore implements PhotoConsentStore {
  static const _consentKey = 'nutrition_photo_gemini_notice_accepted';
  final FlutterSecureStorage _storage;

  SecurePhotoConsentStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<bool> hasAccepted() async {
    try {
      return await _storage.read(key: _consentKey) == 'true';
    } catch (e) {
      debugPrint('Failed to read photo consent state: ${e.runtimeType}');
      return false;
    }
  }

  @override
  Future<void> markAccepted() async {
    try {
      await _storage.write(key: _consentKey, value: 'true');
    } catch (e) {
      debugPrint('Failed to write photo consent state: ${e.runtimeType}');
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _consentKey);
    } catch (e) {
      debugPrint('Failed to clear photo consent state: ${e.runtimeType}');
    }
  }
}

class InMemoryPhotoConsentStore implements PhotoConsentStore {
  bool _accepted;
  bool failReads;

  InMemoryPhotoConsentStore({bool accepted = false, this.failReads = false})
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

final photoConsentStoreProvider = Provider<PhotoConsentStore>((ref) {
  return SecurePhotoConsentStore();
});
