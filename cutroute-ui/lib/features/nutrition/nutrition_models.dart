import '../../core/utils/date_formatting.dart';
import 'meal_image_picker.dart';
import 'meal_photo_draft_store.dart';

/// Limits the backend enforces on meal fields
/// (`backend/schemas/common.py`). Keep in step with the backend: the client
/// checks them first so people get a plain message instead of a server error.
class MealLimits {
  static const int nameMaxLength = 100;
  static const int estimateTextMaxLength = 300;
  static const int caloriesMin = 0;
  static const int caloriesMax = 5000;
  static const double macroGramsMin = 0.0;
  static const double macroGramsMax = 1000.0;

  const MealLimits._();
}

/// Closed list of meal types matching `MealType` in `backend/schemas/common.py`.
/// Display order on the day view follows enum order.
enum MealType {
  breakfast('breakfast', 'Breakfast', 'Breakfast'),
  lunch('lunch', 'Lunch', 'Lunch'),
  snack('snack', 'Snack', 'Snack'),
  dinner('dinner', 'Dinner', 'Dinner'),
  beverage('beverage', 'Drink', 'Drinks');

  const MealType(this.wire, this.formLabel, this.headingLabel);

  final String wire;
  final String formLabel;
  final String headingLabel;

  /// Returns null when the server value is null or not in the closed list so
  /// unknown types are never silently turned into another type.
  static MealType? fromWire(Object? value) {
    for (final type in values) {
      if (type.wire == value) return type;
    }
    return null;
  }
}

/// Closed list of meal sources matching `MealSource` in
/// `backend/schemas/common.py`.
enum MealSource {
  manual('manual'),
  photo('photo'),
  text('text'),
  repeat('repeat');

  const MealSource(this.wire);

  final String wire;

  bool get isEstimate => this == MealSource.photo || this == MealSource.text;

  static MealSource? fromWire(Object? value) {
    for (final source in values) {
      if (source.wire == value) return source;
    }
    return null;
  }
}

/// The database stores `numeric(5,1)` for macro grams; round before sending
/// and comparing so values like `20.16` match what the server echoes back.
double roundMacroGrams(double value) => double.parse(value.toStringAsFixed(1));

class Meal {
  final String id;
  final String userId;
  final String name;
  final int calories;
  final double? proteinG;
  final double? carbsG;
  final double? fatG;
  final double? fiberG;
  final MealType? mealType;
  final String date;
  final MealSource? source;
  final DateTime? loggedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Meal({
    required this.id,
    required this.userId,
    required this.name,
    required this.calories,
    this.proteinG,
    this.carbsG,
    this.fatG,
    this.fiberG,
    this.mealType,
    required this.date,
    this.source,
    this.loggedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Meal.fromJson(Map<String, dynamic> json) {
    return Meal(
      id: json['id'] as String,
      userId: json['user_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      calories: (json['calories'] as num?)?.toInt() ?? 0,
      proteinG: (json['protein_g'] as num?)?.toDouble(),
      carbsG: (json['carbs_g'] as num?)?.toDouble(),
      fatG: (json['fat_g'] as num?)?.toDouble(),
      fiberG: (json['fiber_g'] as num?)?.toDouble(),
      mealType: MealType.fromWire(json['meal_type']),
      date: json['date'] as String,
      source: MealSource.fromWire(json['source']),
      loggedAt: json['logged_at'] != null
          ? DateTime.tryParse(json['logged_at'] as String)
          : null,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse(json['updated_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

class MealDraft {
  final String id;
  final String name;
  final int calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double? fiberG;
  final MealType mealType;
  final String date;
  final MealSource source;

  const MealDraft({
    required this.id,
    required this.name,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    this.fiberG,
    required this.mealType,
    required this.date,
    required this.source,
  });

  String get normalizedName => name.trim();
  double get normalizedProteinG => roundMacroGrams(proteinG);
  double get normalizedCarbsG => roundMacroGrams(carbsG);
  double get normalizedFatG => roundMacroGrams(fatG);
  double? get normalizedFiberG =>
      fiberG == null ? null : roundMacroGrams(fiberG!);

  Map<String, dynamic> toCreateJson() => {
    'id': id,
    'name': normalizedName,
    'calories': calories,
    'protein_g': normalizedProteinG,
    'carbs_g': normalizedCarbsG,
    'fat_g': normalizedFatG,
    'fiber_g': normalizedFiberG,
    'meal_type': mealType.wire,
    'date': date,
    'source': source.wire,
  };

  /// Full payload accepted by `PUT /api/meals/{id}` (`MealUpdate` omits `id` and
  /// `source`). Used to reconcile when an idempotent `POST` returned an older
  /// row from a lost response.
  Map<String, dynamic> toFullUpdateJson() => {
    'name': normalizedName,
    'calories': calories,
    'protein_g': normalizedProteinG,
    'carbs_g': normalizedCarbsG,
    'fat_g': normalizedFatG,
    'fiber_g': normalizedFiberG,
    'meal_type': mealType.wire,
    'date': date,
  };

  /// Partial update containing only the fields that differ from [original].
  /// Clearing fiber sends `'fiber_g': null`; `source` is never sent on edit.
  Map<String, dynamic> toUpdateJson(Meal original) {
    final patch = <String, dynamic>{};
    if (normalizedName != original.name.trim()) {
      patch['name'] = normalizedName;
    }
    if (calories != original.calories) {
      patch['calories'] = calories;
    }
    if (original.proteinG == null ||
        normalizedProteinG != roundMacroGrams(original.proteinG!)) {
      patch['protein_g'] = normalizedProteinG;
    }
    if (original.carbsG == null ||
        normalizedCarbsG != roundMacroGrams(original.carbsG!)) {
      patch['carbs_g'] = normalizedCarbsG;
    }
    if (original.fatG == null ||
        normalizedFatG != roundMacroGrams(original.fatG!)) {
      patch['fat_g'] = normalizedFatG;
    }
    final origFiber = original.fiberG == null
        ? null
        : roundMacroGrams(original.fiberG!);
    if (normalizedFiberG != origFiber) {
      patch['fiber_g'] = normalizedFiberG;
    }
    if (mealType != original.mealType) {
      patch['meal_type'] = mealType.wire;
    }
    if (date != original.date) {
      patch['date'] = date;
    }
    return patch;
  }

  /// True when the server's returned meal matches everything this draft sent
  /// (after database rounding and name trimming).
  bool matchesCreatedMeal(Meal serverMeal) {
    final serverFiber = serverMeal.fiberG == null
        ? null
        : roundMacroGrams(serverMeal.fiberG!);
    return serverMeal.name.trim() == normalizedName &&
        serverMeal.calories == calories &&
        serverMeal.proteinG != null &&
        roundMacroGrams(serverMeal.proteinG!) == normalizedProteinG &&
        serverMeal.carbsG != null &&
        roundMacroGrams(serverMeal.carbsG!) == normalizedCarbsG &&
        serverMeal.fatG != null &&
        roundMacroGrams(serverMeal.fatG!) == normalizedFatG &&
        serverFiber == normalizedFiberG &&
        serverMeal.mealType == mealType &&
        serverMeal.date == date;
  }
}

class DailyMealTotal {
  final DateTime date;
  final int calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double? fiberG;
  final int mealCount;
  final int fiberMealCount;

  const DailyMealTotal({
    required this.date,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    this.fiberG,
    required this.mealCount,
    required this.fiberMealCount,
  });

  factory DailyMealTotal.fromJson(Map<String, dynamic> json) {
    return DailyMealTotal(
      date: parseWireDate(json['date'] as String),
      calories: (json['calories'] as num?)?.toInt() ?? 0,
      proteinG: (json['protein_g'] as num?)?.toDouble() ?? 0.0,
      carbsG: (json['carbs_g'] as num?)?.toDouble() ?? 0.0,
      fatG: (json['fat_g'] as num?)?.toDouble() ?? 0.0,
      fiberG: (json['fiber_g'] as num?)?.toDouble(),
      mealCount: (json['meal_count'] as num?)?.toInt() ?? 0,
      fiberMealCount: (json['fiber_meal_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class MealTargets {
  final int? dailyCalorieTarget;
  final int? dailyProteinTargetG;
  final int? dailyCarbsTargetG;
  final int? dailyFatTargetG;

  const MealTargets({
    this.dailyCalorieTarget,
    this.dailyProteinTargetG,
    this.dailyCarbsTargetG,
    this.dailyFatTargetG,
  });

  factory MealTargets.fromJson(Map<String, dynamic> json) {
    return MealTargets(
      dailyCalorieTarget: (json['daily_calorie_target'] as num?)?.toInt(),
      dailyProteinTargetG: (json['daily_protein_target_g'] as num?)?.toInt(),
      dailyCarbsTargetG: (json['daily_carbs_target_g'] as num?)?.toInt(),
      dailyFatTargetG: (json['daily_fat_target_g'] as num?)?.toInt(),
    );
  }
}

class MealConsumed {
  final int calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double fiberG;
  final int? mealCount;
  final int? fiberMealCount;

  const MealConsumed({
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.fiberG,
    this.mealCount,
    this.fiberMealCount,
  });

  factory MealConsumed.fromJson(Map<String, dynamic> json) {
    return MealConsumed(
      calories: (json['calories'] as num?)?.toInt() ?? 0,
      proteinG: (json['protein_g'] as num?)?.toDouble() ?? 0.0,
      carbsG: (json['carbs_g'] as num?)?.toDouble() ?? 0.0,
      fatG: (json['fat_g'] as num?)?.toDouble() ?? 0.0,
      fiberG: (json['fiber_g'] as num?)?.toDouble() ?? 0.0,
      mealCount: (json['meal_count'] as num?)?.toInt(),
      fiberMealCount: (json['fiber_meal_count'] as num?)?.toInt(),
    );
  }
}

class DailySummary {
  final String date;
  final MealTargets? targets;
  final MealConsumed consumed;
  final bool cardioAddsToBudget;
  final int cardioKcal;

  const DailySummary({
    required this.date,
    required this.targets,
    required this.consumed,
    this.cardioAddsToBudget = false,
    this.cardioKcal = 0,
  });

  factory DailySummary.fromJson(Map<String, dynamic> json) {
    final targetsRaw = json['targets'];
    return DailySummary(
      date: json['date'] as String? ?? '',
      targets: targetsRaw is Map<String, dynamic>
          ? MealTargets.fromJson(targetsRaw)
          : (targetsRaw is Map
                ? MealTargets.fromJson(Map<String, dynamic>.from(targetsRaw))
                : null),
      consumed: MealConsumed.fromJson(
        Map<String, dynamic>.from(json['consumed'] as Map? ?? const {}),
      ),
      cardioAddsToBudget: json['cardio_adds_to_budget'] == true,
      cardioKcal: (json['cardio_kcal'] as num?)?.toInt() ?? 0,
    );
  }
}

enum MealFormMode { add, edit, repeat }

class MealFormArgs {
  final MealFormMode mode;
  final DateTime date;
  final Meal? meal;
  final MealPhotoDraft? draft;
  final PickedMealImage? lostPhoto;
  final MealType? presetMealType;

  const MealFormArgs({
    required this.mode,
    required this.date,
    this.meal,
    this.draft,
    this.lostPhoto,
    this.presetMealType,
  });
}

enum EstimateConfidence {
  low('low', 'Rough guess'),
  medium('medium', 'Fairly sure'),
  high('high', 'Quite sure');

  const EstimateConfidence(this.wire, this.label);

  final String wire;
  final String label;

  static EstimateConfidence fromWire(Object? value) {
    for (final c in values) {
      if (c.wire == value) return c;
    }
    return EstimateConfidence.low;
  }
}

class EstimatedDish {
  final String name;
  final int calories;
  final double proteinG;
  final double carbsG;
  final double fatG;

  const EstimatedDish({
    required this.name,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  });

  factory EstimatedDish.fromJson(Map<String, dynamic> json) {
    return EstimatedDish(
      name: json['name'] as String? ?? '',
      calories: (json['calories'] as num?)?.toInt() ?? 0,
      proteinG: (json['protein_g'] as num?)?.toDouble() ?? 0.0,
      carbsG: (json['carbs_g'] as num?)?.toDouble() ?? 0.0,
      fatG: (json['fat_g'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class EstimatedTotals {
  final int calories;
  final double proteinG;
  final double carbsG;
  final double fatG;

  const EstimatedTotals({
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  });

  factory EstimatedTotals.fromJson(Map<String, dynamic> json) {
    return EstimatedTotals(
      calories: (json['calories'] as num?)?.toInt() ?? 0,
      proteinG: (json['protein_g'] as num?)?.toDouble() ?? 0.0,
      carbsG: (json['carbs_g'] as num?)?.toDouble() ?? 0.0,
      fatG: (json['fat_g'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class EstimateSource {
  final String title;
  final String url;

  const EstimateSource({required this.title, required this.url});

  static EstimateSource? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawUrl = raw['url'];
    if (rawUrl is! String || rawUrl.trim().isEmpty) return null;
    final rawTitle = raw['title'];
    final title = rawTitle is String && rawTitle.trim().isNotEmpty
        ? rawTitle.trim()
        : rawUrl.trim();
    return EstimateSource(title: title, url: rawUrl);
  }
}

class MealEstimate {
  final List<EstimatedDish> dishes;
  final EstimatedTotals total;
  final EstimateConfidence confidence;
  final MealSource source;
  final List<EstimateSource> sources;
  final String? searchSuggestionsHtml;

  const MealEstimate({
    required this.dishes,
    required this.total,
    required this.confidence,
    required this.source,
    this.sources = const [],
    this.searchSuggestionsHtml,
  });

  factory MealEstimate.fromJson(Map<String, dynamic> json) {
    final rawDishes = json['dishes'] as List? ?? const [];
    final dishes = rawDishes
        .map(
          (item) =>
              EstimatedDish.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
    final total = EstimatedTotals.fromJson(
      Map<String, dynamic>.from(json['total'] as Map? ?? const {}),
    );
    final source = MealSource.fromWire(json['source']) ?? MealSource.text;
    final rawSources = json['sources'];
    final sources = rawSources is List
        ? rawSources
              .map(EstimateSource.tryFromJson)
              .whereType<EstimateSource>()
              .toList(growable: false)
        : const <EstimateSource>[];
    final rawSuggestionsHtml = json['search_suggestions_html'];
    final searchSuggestionsHtml =
        rawSuggestionsHtml is String && rawSuggestionsHtml.trim().isNotEmpty
        ? rawSuggestionsHtml
        : null;
    return MealEstimate(
      dishes: dishes,
      total: total,
      confidence: EstimateConfidence.fromWire(json['confidence']),
      source: source,
      sources: sources,
      searchSuggestionsHtml: searchSuggestionsHtml,
    );
  }
}
