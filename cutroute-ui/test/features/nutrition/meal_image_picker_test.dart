import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:cutroute/features/nutrition/meal_image_picker.dart';

class _FakeImagePickerPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements ImagePickerPlatform {
  int getLostDataCalls = 0;
  LostDataResponse lostDataResponse = LostDataResponse.empty();
  Object? lostDataError;

  @override
  Future<LostDataResponse> getLostData() async {
    getLostDataCalls++;
    final err = lostDataError;
    if (err != null) throw err;
    return lostDataResponse;
  }
}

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

  group('DeviceMealImagePicker.retrieveLost', () {
    late Directory tempDir;
    late ImagePickerPlatform originalPlatform;
    late _FakeImagePickerPlatform fakePlatform;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('meal_lost_picker_test_');
      originalPlatform = ImagePickerPlatform.instance;
      fakePlatform = _FakeImagePickerPlatform();
      ImagePickerPlatform.instance = fakePlatform;
    });

    tearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      ImagePickerPlatform.instance = originalPlatform;
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('returns bytes and deletes temp file on Android', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final file = File('${tempDir.path}${Platform.pathSeparator}lost.jpg');
      final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 7, 8, 9]);
      await file.writeAsBytes(bytes);

      fakePlatform.lostDataResponse = LostDataResponse(
        file: XFile(file.path),
        type: RetrieveType.image,
      );

      final picker = DeviceMealImagePicker();
      final lost = await picker.retrieveLost();

      expect(fakePlatform.getLostDataCalls, 1);
      expect(lost, isNotNull);
      expect(lost!.bytes, bytes);
      expect(file.existsSync(), isFalse);
    });

    test('returns null on Android when response is empty', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      fakePlatform.lostDataResponse = LostDataResponse.empty();

      final picker = DeviceMealImagePicker();
      final lost = await picker.retrieveLost();

      expect(fakePlatform.getLostDataCalls, 1);
      expect(lost, isNull);
    });

    test('returns null on Android when lost data is not an image', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final file = File('${tempDir.path}${Platform.pathSeparator}lost.mp4');
      await file.writeAsBytes([1, 2, 3]);
      fakePlatform.lostDataResponse = LostDataResponse(
        file: XFile(file.path),
        type: RetrieveType.video,
      );

      final picker = DeviceMealImagePicker();
      final lost = await picker.retrieveLost();

      expect(fakePlatform.getLostDataCalls, 1);
      expect(lost, isNull);
    });

    test(
      'returns null on Android when plugin returns exception or throws',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        fakePlatform.lostDataResponse = LostDataResponse(
          exception: PlatformException(code: 'lost_err'),
        );

        final picker = DeviceMealImagePicker();
        expect(await picker.retrieveLost(), isNull);

        fakePlatform.lostDataError = PlatformException(code: 'boom');
        expect(await picker.retrieveLost(), isNull);
        expect(fakePlatform.getLostDataCalls, 2);
      },
    );

    test('returns null on non-Android without calling plugin', () async {
      for (final platform in [
        TargetPlatform.iOS,
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        final picker = DeviceMealImagePicker();
        final lost = await picker.retrieveLost();
        expect(lost, isNull);
      }
      expect(fakePlatform.getLostDataCalls, 0);
    });
  });
}
