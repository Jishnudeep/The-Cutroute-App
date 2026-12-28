import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/consent_store.dart';

typedef PhotoConsentStore = ConsentStore;

class SecurePhotoConsentStore extends SecureConsentStore {
  SecurePhotoConsentStore({super.storage})
    : super(
        storageKey: 'nutrition_photo_gemini_notice_accepted_v2',
        logLabel: 'photo consent',
      );
}

class InMemoryPhotoConsentStore extends InMemoryConsentStore {
  InMemoryPhotoConsentStore({super.accepted, super.failReads});
}

final photoConsentStoreProvider = Provider<PhotoConsentStore>((ref) {
  return SecurePhotoConsentStore();
});
