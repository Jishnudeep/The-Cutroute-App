import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_exception.dart';
import 'food_progress_logic.dart';
import 'meal_repository.dart';
import 'nutrition_logic.dart';
import 'nutrition_models.dart';

typedef Clock = DateTime Function();

/// Clock provider for local day calculations; tests override this to step past
/// midnight or check suggested meal types.
final nutritionClockProvider = Provider<Clock>((ref) => DateTime.now);

/// Daily meal totals covering Monday 51 weeks before this week's Monday
/// through today, so switching Food range chips never refetches.
final dailyMealsProvider = FutureProvider.autoDispose<List<DailyMealTotal>>((
  ref,
) {
  final today = stripTime(ref.watch(nutritionClockProvider)());
  final days = foodDailyQueryDays(today);
  return ref.watch(mealRepositoryProvider).getDaily(days: days);
}, retry: (_, _) => null);

class SelectedNutritionDateNotifier extends Notifier<DateTime> {
  bool _followingToday = true;

  @override
  DateTime build() {
    _followingToday = true;
    return stripTime(ref.read(nutritionClockProvider)());
  }

  void select(DateTime day) {
    final normalized = stripTime(day);
    final today = stripTime(ref.read(nutritionClockProvider)());
    final effective = normalized.isAfter(today) ? today : normalized;
    _followingToday = !effective.isBefore(today);
    state = effective;
  }

  void step(int delta) {
    select(stepCalendarDay(state, delta));
  }

  void selectToday() {
    _followingToday = true;
    state = stripTime(ref.read(nutritionClockProvider)());
  }

  bool syncWithClock() {
    final today = stripTime(ref.read(nutritionClockProvider)());
    if (_followingToday && state != today) {
      state = today;
      return true;
    }
    return false;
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
  final bool canRetryActionError;

  const NutritionDayState({
    required this.date,
    this.meals,
    this.summary,
    this.isLoading = false,
    this.isRefreshing = false,
    this.loadError,
    this.actionError,
    this.canRetryActionError = false,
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
    bool? canRetryActionError,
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
      canRetryActionError: canRetryActionError ?? this.canRetryActionError,
    );
  }
}

const Object _sentinel = Object();

class NutritionDayController extends Notifier<NutritionDayState> {
  int _requestSeq = 0;
  String? _pendingInitialWireDate;
  bool _active = false;
  int _buildGen = 0;

  bool get _isMounted => ref.mounted && _active;

  @override
  NutritionDayState build() {
    final gen = ++_buildGen;
    _active = true;
    ref.onDispose(() {
      if (_buildGen == gen) {
        _active = false;
      }
    });
    _requestSeq = 0;
    final dateNotifier = ref.read(selectedNutritionDateProvider.notifier);
    dateNotifier.syncWithClock();
    final wireDate = formatWireDate(ref.read(selectedNutritionDateProvider));
    _pendingInitialWireDate = wireDate;
    Future.microtask(() {
      if (!_isMounted) return;
      if (_pendingInitialWireDate == wireDate) {
        _pendingInitialWireDate = null;
        loadDay(wireDate);
      }
    });
    return NutritionDayState(date: wireDate, isLoading: true);
  }

  Future<void> onTabEntered() async {
    if (!_isMounted) return;
    final dateNotifier = ref.read(selectedNutritionDateProvider.notifier);
    final movedToNewToday = dateNotifier.syncWithClock();
    final wireDate = formatWireDate(ref.read(selectedNutritionDateProvider));
    if (_pendingInitialWireDate != null) {
      if (!movedToNewToday && _pendingInitialWireDate == wireDate) {
        return;
      }
      _pendingInitialWireDate = null;
      return loadDay(wireDate);
    }
    if (movedToNewToday) {
      return loadDay(wireDate);
    }
    return loadDay(wireDate, keepExisting: true);
  }

  Future<void> syncClockIfNeeded() async {
    if (!_isMounted) return;
    final movedToNewToday = ref
        .read(selectedNutritionDateProvider.notifier)
        .syncWithClock();
    if (!movedToNewToday) return;
    final wireDate = formatWireDate(ref.read(selectedNutritionDateProvider));
    _pendingInitialWireDate = null;
    await loadDay(wireDate);
  }

  Future<void> loadDay(String wireDate, {bool keepExisting = false}) async {
    if (!_isMounted) return;
    _pendingInitialWireDate = null;
    final seq = ++_requestSeq;
    final repo = ref.read(mealRepositoryProvider);
    final canKeep = keepExisting && state.date == wireDate && state.hasData;

    state = canKeep
        ? state.copyWith(
            isLoading: false,
            isRefreshing: true,
            loadError: null,
            actionError: null,
            canRetryActionError: false,
          )
        : NutritionDayState(date: wireDate, isLoading: true);

    try {
      final results = await Future.wait<Object>([
        repo.listForDate(wireDate),
        repo.summaryForDate(wireDate),
      ]);
      if (!_isMounted || seq != _requestSeq) return;
      state = NutritionDayState(
        date: wireDate,
        meals: results[0] as List<Meal>,
        summary: results[1] as DailySummary,
      );
    } catch (e) {
      debugPrint('Failed to load nutrition day $wireDate: $e');
      if (!_isMounted || seq != _requestSeq) return;
      if (canKeep) {
        state = state.copyWith(
          isLoading: false,
          isRefreshing: false,
          actionError: e,
          canRetryActionError: true,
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
    if (!_isMounted) return Future<void>.value();
    ref.read(selectedNutritionDateProvider.notifier).select(day);
    final wireDate = formatWireDate(ref.read(selectedNutritionDateProvider));
    return loadDay(wireDate);
  }

  Future<void> stepDay(int delta) {
    if (!_isMounted) return Future<void>.value();
    ref.read(selectedNutritionDateProvider.notifier).step(delta);
    final wireDate = formatWireDate(ref.read(selectedNutritionDateProvider));
    return loadDay(wireDate);
  }

  Future<void> refresh() {
    if (!_isMounted) return Future<void>.value();
    final wireDate = formatWireDate(ref.read(selectedNutritionDateProvider));
    return loadDay(wireDate, keepExisting: true);
  }

  Future<void> refreshForDate(DateTime targetDate) {
    if (!_isMounted) return Future<void>.value();
    ref.invalidate(dailyMealsProvider);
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
    if (!_isMounted) return;
    state = state.copyWith(actionError: null, canRetryActionError: false);
    final repo = ref.read(mealRepositoryProvider);
    try {
      await repo.delete(meal.id);
    } on ApiException catch (e) {
      if (e.statusCode != 404) {
        if (_isMounted) {
          state = state.copyWith(actionError: e, canRetryActionError: false);
        }
        return;
      }
    } catch (e) {
      if (_isMounted) {
        state = state.copyWith(actionError: e, canRetryActionError: false);
      }
      return;
    }
    if (!_isMounted) return;
    ref.invalidate(dailyMealsProvider);
    await refresh();
  }
}

final nutritionDayControllerProvider =
    NotifierProvider<NutritionDayController, NutritionDayState>(
      NutritionDayController.new,
    );
