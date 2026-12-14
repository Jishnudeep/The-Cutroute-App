import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cutroute/features/nutrition/meal_image_picker.dart';

class _FakeImagePicker extends Fake implements ImagePicker {
  final XFile? result;

  _FakeImagePicker(this.result);

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    return result;
  }
}

void main() {
  group('shouldDeletePickedCopy', () {
    test('deletes only on Android and iOS when not on web', () {
      expect(
        shouldDeletePickedCopy(TargetPlatform.android, isWeb: false),
        isTrue,
      );
      expect(shouldDeletePickedCopy(TargetPlatform.iOS, isWeb: false), isTrue);
      expect(
        shouldDeletePickedCopy(TargetPlatform.windows, isWeb: false),
        isFalse,
      );
      expect(
        shouldDeletePickedCopy(TargetPlatform.macOS, isWeb: false),
        isFalse,
      );
      expect(
        shouldDeletePickedCopy(TargetPlatform.linux, isWeb: false),
        isFalse,
      );
      expect(
        shouldDeletePickedCopy(TargetPlatform.fuchsia, isWeb: false),
        isFalse,
      );
    });

    test('never deletes on web for any platform', () {
      for (final platform in TargetPlatform.values) {
        expect(shouldDeletePickedCopy(platform, isWeb: true), isFalse);
      }
    });
  });

  group('DeviceMealImagePicker.pick', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('meal_picker_test_');
    });

    tearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('leaves original file untouched on Windows', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final file = File('${tempDir.path}${Platform.pathSeparator}photo.jpg');
      final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
      await file.writeAsBytes(bytes);

      final picker = DeviceMealImagePicker(
        picker: _FakeImagePicker(XFile(file.path)),
      );
      final picked = await picker.pick(MealImageSource.gallery);

      expect(picked, isNotNull);
      expect(picked!.bytes, bytes);
      expect(file.existsSync(), isTrue);
    });

    test('deletes temporary copy on Android', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final file = File('${tempDir.path}${Platform.pathSeparator}temp.jpg');
      final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 4, 5, 6]);
      await file.writeAsBytes(bytes);

      final picker = DeviceMealImagePicker(
        picker: _FakeImagePicker(XFile(file.path)),
      );
      final picked = await picker.pick(MealImageSource.camera);

      expect(picked, isNotNull);
      expect(picked!.bytes, bytes);
      expect(file.existsSync(), isFalse);
    });
  });
}
