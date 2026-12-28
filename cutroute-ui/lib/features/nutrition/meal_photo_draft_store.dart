import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../core/utils/date_formatting.dart';
import 'nutrition_models.dart';

/// Small form snapshot stored on Android just before opening the camera or
/// gallery so a process kill does not lose the day or typed meal fields.
/// Never stores photo bytes.
class MealPhotoDraft {
  final DateTime date;
  final MealType? mealType;
  final String name;
  final String calories;
  final String protein;
  final String carbs;
  final String fat;
  final String fiber;
  final String details;
  final MealSource source;
  final DateTime savedAt;

  const MealPhotoDraft({
    required this.date,
    required this.mealType,
    required this.name,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.fiber,
    this.details = '',
    required this.source,
    required this.savedAt,
  });

  bool get hasTypedContent =>
      name.trim().isNotEmpty ||
      calories.trim().isNotEmpty ||
      protein.trim().isNotEmpty ||
      carbs.trim().isNotEmpty ||
      fat.trim().isNotEmpty ||
      fiber.trim().isNotEmpty ||
      details.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    'date': formatWireDate(date),
    'meal_type': mealType?.wire,
    'name': name,
    'calories': calories,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'fiber': fiber,
    'details': details,
    'source': source.wire,
    'saved_at_ms': savedAt.millisecondsSinceEpoch,
  };

  static MealPhotoDraft? fromJson(Map<String, dynamic> json) {
    final rawDate = json['date'];
    final rawSavedAt = json['saved_at_ms'];
    if (rawDate is! String || rawSavedAt is! int) return null;
    final DateTime parsedDate;
    try {
      parsedDate = parseWireDate(rawDate);
    } catch (_) {
      return null;
    }
    return MealPhotoDraft(
      date: parsedDate,
      mealType: MealType.fromWire(json['meal_type']),
      name: json['name'] is String ? json['name'] as String : '',
      calories: json['calories'] is String ? json['calories'] as String : '',
      protein: json['protein'] is String ? json['protein'] as String : '',
      carbs: json['carbs'] is String ? json['carbs'] as String : '',
      fat: json['fat'] is String ? json['fat'] as String : '',
      fiber: json['fiber'] is String ? json['fiber'] as String : '',
      details: json['details'] is String ? json['details'] as String : '',
      source: MealSource.fromWire(json['source']) ?? MealSource.manual,
      savedAt: DateTime.fromMillisecondsSinceEpoch(rawSavedAt),
    );
  }
}

abstract class MealPhotoDraftStore {
  Future<MealPhotoDraft?> read();
  Future<void> write(MealPhotoDraft draft);
  Future<void> clear();
}

class SecureMealPhotoDraftStore implements MealPhotoDraftStore {
  static const _draftKey = 'nutrition_meal_photo_draft';
  final FlutterSecureStorage _storage;

  SecureMealPhotoDraftStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<MealPhotoDraft?> read() async {
    try {
      final raw = await _storage.read(key: _draftKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return MealPhotoDraft.fromJson(Map<String, dynamic>.from(decoded));
    } catch (e) {
      debugPrint('Failed to read meal photo draft: ${e.runtimeType}');
      return null;
    }
  }

  @override
  Future<void> write(MealPhotoDraft draft) async {
    try {
      await _storage.write(key: _draftKey, value: jsonEncode(draft.toJson()));
    } catch (e) {
      debugPrint('Failed to write meal photo draft: ${e.runtimeType}');
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _draftKey);
    } catch (e) {
      debugPrint('Failed to clear meal photo draft: ${e.runtimeType}');
    }
  }
}

class InMemoryMealPhotoDraftStore implements MealPhotoDraftStore {
  MealPhotoDraft? _draft;
  bool failReads;
  bool failWrites;
  bool failClears;

  InMemoryMealPhotoDraftStore({
    MealPhotoDraft? draft,
    this.failReads = false,
    this.failWrites = false,
    this.failClears = false,
  }) : _draft = draft;

  @override
  Future<MealPhotoDraft?> read() async {
    if (failReads) {
      throw StateError('Simulated read failure');
    }
    return _draft;
  }

  @override
  Future<void> write(MealPhotoDraft draft) async {
    if (failWrites) {
      throw StateError('Simulated write failure');
    }
    _draft = draft;
  }

  @override
  Future<void> clear() async {
    if (failClears) {
      throw StateError('Simulated clear failure');
    }
    _draft = null;
  }
}

final mealPhotoDraftStoreProvider = Provider<MealPhotoDraftStore>((ref) {
  return SecureMealPhotoDraftStore();
});
