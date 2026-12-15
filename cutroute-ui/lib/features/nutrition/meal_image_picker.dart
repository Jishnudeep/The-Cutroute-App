import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

enum MealImageSource { camera, gallery }

class CameraPermissionDeniedException implements Exception {
  const CameraPermissionDeniedException();
}

/// Image bytes read from the picker. Never retains file paths in state.
class PickedMealImage {
  final Uint8List bytes;

  const PickedMealImage(this.bytes);
}

abstract class MealImagePicker {
  Future<PickedMealImage?> pick(MealImageSource source);
  Future<PickedMealImage?> retrieveLost();
}

/// Returns true when the picked file is a temporary copy owned by the picker
/// rather than the user's original file on disk.
bool shouldDeletePickedCopy(TargetPlatform platform, {required bool isWeb}) {
  if (isWeb) return false;
  return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
}

class DeviceMealImagePicker implements MealImagePicker {
  final ImagePicker _picker;

  DeviceMealImagePicker({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  Future<PickedMealImage> _readAndDeleteTempFile(XFile file) async {
    try {
      final bytes = await file.readAsBytes();
      return PickedMealImage(bytes);
    } finally {
      if (shouldDeletePickedCopy(defaultTargetPlatform, isWeb: kIsWeb) &&
          file.path.isNotEmpty) {
        try {
          await File(file.path).delete();
        } catch (e) {
          debugPrint('Best-effort temp photo delete skipped: ${e.runtimeType}');
        }
      }
    }
  }

  @override
  Future<PickedMealImage?> pick(MealImageSource source) async {
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: source == MealImageSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 80,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      if (source == MealImageSource.camera &&
          (code == 'camera_access_denied' ||
              code.contains('camera') && code.contains('denied') ||
              code.contains('permission'))) {
        throw const CameraPermissionDeniedException();
      }
      rethrow;
    }

    if (file == null) return null;
    return _readAndDeleteTempFile(file);
  }

  @override
  Future<PickedMealImage?> retrieveLost() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    final LostDataResponse response;
    try {
      response = await _picker.retrieveLostData();
    } catch (e) {
      debugPrint('Lost photo check failed: ${e.runtimeType}');
      return null;
    }
    if (response.isEmpty) return null;
    if (response.exception != null) {
      debugPrint(
        'Lost photo picker exception: ${response.exception.runtimeType}',
      );
      return null;
    }
    if (response.type != RetrieveType.image) {
      return null;
    }
    final file = response.file;
    if (file == null) return null;
    try {
      return await _readAndDeleteTempFile(file);
    } catch (e) {
      debugPrint('Lost photo read failed: ${e.runtimeType}');
      return null;
    }
  }
}

final mealImagePickerProvider = Provider<MealImagePicker>((ref) {
  return DeviceMealImagePicker();
});
