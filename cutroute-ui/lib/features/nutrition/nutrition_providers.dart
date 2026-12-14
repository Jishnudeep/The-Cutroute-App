import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_exception.dart';
import 'meal_repository.dart';
import 'nutrition_logic.dart';
import 'nutrition_models.dart';

typedef Clock = DateTime Function();

/// Clock provider for local day calculations; tests override this to step past
/// midnight or check suggested meal types.
final nutritionClockProvider = Provider<Clock>((ref) => DateTime.now);

class SelectedNutritionDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => stripTime(ref.read(nutritionClockProvider)());

  void select(DateTime day) {
    final normalized = stripTime(day);
    final today = stripTime(ref.read(nutritionClockProvider)());
    state = normalized.isAfter(today) ? today : normalized;
  }

  void step(int delta) {
    select(stepCalendarDay(state, delta));
  }

  void selectToday() {
    state = stripTime(ref.read(nutritionClockProvider)());
  }
}

final selectedNutritionDateProvider =
    NotifierProvider<SelectedNutritionDateNotifier, DateTime>(
      SelectedNutritionDateNotifier.new,
    );

class NutritionDayState {
  final String date;
  final List<Meal>? meals;
  final DailySummary? summary;
  final bool isLoading;
  final bool isRefreshing;
  final Object? loadError;
  final Object? actionError;

  const NutritionDayState({
    required this.date,
    this.meals,
    this.summary,
    this.isLoading = false,
    this.isRefreshing = false,
    this.loadError,
    this.actionError,
  });

  bool get hasData => meals != null && summary != null;

  NutritionDayState copyWith({
    String? date,
    List<Meal>? meals,
    DailySummary? summary,
    bool? isLoading,
    bool? isRefreshing,
    Object? loadError = _sentinel,
    Object? actionError = _sentinel,
  }) {
    return NutritionDayState(
      date: date ?? this.date,
      meals: meals ?? this.meals,
      summary: summary ?? this.summary,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      loadError: identical(loadError, _sentinel) ? this.loadError : loadError,
      actionError: identical(actionError, _sentinel)
          ? this.actionError
          : actionError,
    );
  }
}

const Object _sentinel = Object();

class NutritionDayController extends Notifier<NutritionDayState> {
  int _requestSeq = 0;

  @override
  NutritionDayState build() {
    final wireDate = formatWireDate(ref.read(selectedNutritionDateProvider));
    Future.microtask(() => loadDay(wireDate));
    return NutritionDayState(date: wireDate, isLoading: true);
  }

  Future<void> loadDay(String wireDate, {bool keepExisting = false}) async {
    final seq = ++_requestSeq;
    final repo = ref.read(mealRepositoryProvider);
    final canKeep = keepExisting && state.date == wireDate && state.hasData;

    state = canKeep
        ? state.copyWith(
            isLoading: false,
            isRefreshing: true,
            loadError: null,
            actionError: null,
          )
        : NutritionDayState(date: wireDate, isLoading: true);

    try {
      final results = await Future.wait<Object>([
        repo.listForDate(wireDate),
        repo.summaryForDate(wireDate),
      ]);
      if (!ref.mounted || seq != _requestSeq) return;
      state = NutritionDayState(
        date: wireDate,
        meals: results[0] as List<Meal>,
        summary: results[1] as DailySummary,
      );
    } catch (e) {
      debugPrint('Failed to load nutrition day $wireDate: $e');
      if (!ref.mounted || seq != _requestSeq) return;
      if (canKeep) {
        state = state.copyWith(
          isLoading: false,
          isRefreshing: false,
          actionError: e,
        );
      } else {
        state = NutritionDayState(
          date: wireDate,
          isLoading: false,
          loadError: e,
        );
      }
    }
  }

  Future<void> selectDate(DateTime day) {
    ref.read(selectedNutritionDateProvider.notifier).select(day);
    final wireDate = formatWireDate(ref.read(selectedNutritionDateProvider));
    return loadDay(wireDate);
  }

  Future<void> stepDay(int delta) {
    ref.read(selectedNutritionDateProvider.notifier).step(delta);
    final wireDate = formatWireDate(ref.read(selectedNutritionDateProvider));
    return loadDay(wireDate);
  }

  Future<void> refresh() {
    final wireDate = formatWireDate(ref.read(selectedNutritionDateProvider));
    return loadDay(wireDate, keepExisting: true);
  }

  Future<void> refreshForDate(DateTime targetDate) {
    final current = stripTime(ref.read(selectedNutritionDateProvider));
    final target = stripTime(targetDate);
    final wireDate = formatWireDate(target);
    if (current != target) {
      ref.read(selectedNutritionDateProvider.notifier).select(target);
      return loadDay(wireDate);
    }
    return loadDay(wireDate, keepExisting: true);
  }

  Future<void> deleteMeal(Meal meal) async {
    state = state.copyWith(actionError: null);
    final repo = ref.read(mealRepositoryProvider);
    try {
      await repo.delete(meal.id);
    } on ApiException catch (e) {
      if (e.statusCode != 404) {
        if (ref.mounted) {
          state = state.copyWith(actionError: e);
        }
        return;
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(actionError: e);
      }
      return;
    }
    if (!ref.mounted) return;
    await refresh();
  }
}

final nutritionDayControllerProvider =
    NotifierProvider<NutritionDayController, NutritionDayState>(
      NutritionDayController.new,
    );
