import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_exception.dart';
import 'cardio_logic.dart';
import 'cardio_models.dart';
import 'cardio_repository.dart';

typedef CardioClock = DateTime Function();

/// Clock provider for local day calculations; tests override this to step past
/// midnight or check 7-day / 30-day boundaries.
final cardioClockProvider = Provider<CardioClock>((ref) => DateTime.now);

class CardioState {
  final DateTime today;
  final List<StepDay>? steps;
  final bool stepsLoading;
  final bool stepsRefreshing;
  final Object? stepsError;

  final List<CardioSession>? sessions;
  final bool sessionsLoading;
  final bool sessionsRefreshing;
  final Object? sessionsLoadError;
  final Object? sessionsActionError;
  final bool canRetrySessionsActionError;

  const CardioState({
    required this.today,
    this.steps,
    this.stepsLoading = false,
    this.stepsRefreshing = false,
    this.stepsError,
    this.sessions,
    this.sessionsLoading = false,
    this.sessionsRefreshing = false,
    this.sessionsLoadError,
    this.sessionsActionError,
    this.canRetrySessionsActionError = false,
  });

  CardioState copyWith({
    DateTime? today,
    List<StepDay>? steps,
    bool? stepsLoading,
    bool? stepsRefreshing,
    Object? stepsError = _sentinel,
    List<CardioSession>? sessions,
    bool? sessionsLoading,
    bool? sessionsRefreshing,
    Object? sessionsLoadError = _sentinel,
    Object? sessionsActionError = _sentinel,
    bool? canRetrySessionsActionError,
  }) {
    return CardioState(
      today: today ?? this.today,
      steps: steps ?? this.steps,
      stepsLoading: stepsLoading ?? this.stepsLoading,
      stepsRefreshing: stepsRefreshing ?? this.stepsRefreshing,
      stepsError: identical(stepsError, _sentinel)
          ? this.stepsError
          : stepsError,
      sessions: sessions ?? this.sessions,
      sessionsLoading: sessionsLoading ?? this.sessionsLoading,
      sessionsRefreshing: sessionsRefreshing ?? this.sessionsRefreshing,
      sessionsLoadError: identical(sessionsLoadError, _sentinel)
          ? this.sessionsLoadError
          : sessionsLoadError,
      sessionsActionError: identical(sessionsActionError, _sentinel)
          ? this.sessionsActionError
          : sessionsActionError,
      canRetrySessionsActionError:
          canRetrySessionsActionError ?? this.canRetrySessionsActionError,
    );
  }
}

const Object _sentinel = Object();

class CardioController extends Notifier<CardioState> {
  int _stepsSeq = 0;
  int _sessionsSeq = 0;
  bool _pendingInitialLoad = false;
  bool _active = false;
  int _buildGen = 0;

  bool get _isMounted => ref.mounted && _active;

  @override
  CardioState build() {
    final gen = ++_buildGen;
    _active = true;
    ref.onDispose(() {
      if (_buildGen == gen) {
        _active = false;
      }
    });
    _stepsSeq = 0;
    _sessionsSeq = 0;
    final today = stripTime(ref.read(cardioClockProvider)());
    _pendingInitialLoad = true;
    Future.microtask(() {
      if (!_isMounted) return;
      if (_pendingInitialLoad) {
        _pendingInitialLoad = false;
        loadAll();
      }
    });
    return CardioState(today: today, stepsLoading: true, sessionsLoading: true);
  }

  Future<void> onTabEntered() async {
    if (!_isMounted) return;
    final nowToday = stripTime(ref.read(cardioClockProvider)());
    if (_pendingInitialLoad) {
      if (nowToday == state.today) {
        return;
      }
      _pendingInitialLoad = false;
      return loadAll(todayOverride: nowToday);
    }
    if (nowToday != state.today) {
      return loadAll(todayOverride: nowToday);
    }
    return loadAll(keepExisting: true);
  }

  Future<void> syncClockIfNeeded() async {
    if (!_isMounted) return;
    final nowToday = stripTime(ref.read(cardioClockProvider)());
    if (nowToday == state.today) return;
    _pendingInitialLoad = false;
    await loadAll(todayOverride: nowToday);
  }

  Future<void> refresh() {
    if (!_isMounted) return Future<void>.value();
    return loadAll(keepExisting: true);
  }

  Future<void> loadAll({
    DateTime? todayOverride,
    bool keepExisting = false,
  }) async {
    if (!_isMounted) return;
    _pendingInitialLoad = false;
    final targetToday =
        todayOverride ?? stripTime(ref.read(cardioClockProvider)());
    if (targetToday != state.today) {
      state = CardioState(
        today: targetToday,
        stepsLoading: true,
        sessionsLoading: true,
      );
      keepExisting = false;
    }
    await Future.wait<void>([
      loadSteps(today: targetToday, keepExisting: keepExisting),
      loadSessions(today: targetToday, keepExisting: keepExisting),
    ]);
  }

  Future<void> loadSteps({DateTime? today, bool keepExisting = false}) async {
    if (!_isMounted) return;
    final targetToday = today ?? state.today;
    final seq = ++_stepsSeq;
    final repo = ref.read(cardioRepositoryProvider);
    final canKeep =
        keepExisting && state.today == targetToday && state.steps != null;

    state = state.copyWith(
      stepsLoading: !canKeep,
      stepsRefreshing: canKeep,
      stepsError: null,
    );

    try {
      final result = await repo.listSteps(days: 8);
      if (!_isMounted || seq != _stepsSeq || state.today != targetToday) {
        return;
      }
      state = state.copyWith(
        steps: result,
        stepsLoading: false,
        stepsRefreshing: false,
        stepsError: null,
      );
    } catch (e) {
      debugPrint('Failed to load steps: $e');
      if (!_isMounted || seq != _stepsSeq || state.today != targetToday) {
        return;
      }
      state = state.copyWith(
        stepsLoading: false,
        stepsRefreshing: false,
        stepsError: e,
      );
    }
  }

  Future<void> loadSessions({
    DateTime? today,
    bool keepExisting = false,
  }) async {
    if (!_isMounted) return;
    final targetToday = today ?? state.today;
    final seq = ++_sessionsSeq;
    final repo = ref.read(cardioRepositoryProvider);
    final canKeep =
        keepExisting && state.today == targetToday && state.sessions != null;

    state = state.copyWith(
      sessionsLoading: !canKeep,
      sessionsRefreshing: canKeep,
      sessionsLoadError: null,
      sessionsActionError: null,
      canRetrySessionsActionError: false,
    );

    try {
      final result = await repo.listSessions(days: recentCardioWindowDays + 1);
      if (!_isMounted || seq != _sessionsSeq || state.today != targetToday) {
        return;
      }
      state = state.copyWith(
        sessions: result,
        sessionsLoading: false,
        sessionsRefreshing: false,
        sessionsLoadError: null,
      );
    } catch (e) {
      debugPrint('Failed to load cardio sessions: $e');
      if (!_isMounted || seq != _sessionsSeq || state.today != targetToday) {
        return;
      }
      if (canKeep) {
        state = state.copyWith(
          sessionsLoading: false,
          sessionsRefreshing: false,
          sessionsActionError: e,
          canRetrySessionsActionError: true,
        );
      } else {
        state = state.copyWith(
          sessionsLoading: false,
          sessionsRefreshing: false,
          sessionsLoadError: e,
        );
      }
    }
  }

  Future<void> refreshSessions() {
    if (!_isMounted) return Future<void>.value();
    return loadSessions(keepExisting: true);
  }

  Future<void> saveSteps({
    required int stepCount,
    required DateTime day,
  }) async {
    if (!_isMounted) return;
    final repo = ref.read(cardioRepositoryProvider);
    final wireDate = formatWireDate(stripTime(day));
    final saved = await repo.saveSteps(stepCount: stepCount, date: wireDate);
    if (!_isMounted) return;
    final current = state.steps;
    if (current != null) {
      final updated = [
        saved,
        for (final item in current)
          if (item.date != saved.date) item,
      ];
      state = state.copyWith(steps: updated, stepsError: null);
    }
    unawaited(loadSteps(today: state.today, keepExisting: true));
  }

  Future<void> deleteSession(CardioSession session) async {
    if (!_isMounted) return;
    state = state.copyWith(
      sessionsActionError: null,
      canRetrySessionsActionError: false,
    );
    final repo = ref.read(cardioRepositoryProvider);
    try {
      await repo.deleteSession(session.id);
    } on ApiException catch (e) {
      if (e.statusCode != 404) {
        if (_isMounted) {
          state = state.copyWith(
            sessionsActionError: e,
            canRetrySessionsActionError: false,
          );
        }
        return;
      }
    } catch (e) {
      if (_isMounted) {
        state = state.copyWith(
          sessionsActionError: e,
          canRetrySessionsActionError: false,
        );
      }
      return;
    }
    if (!_isMounted) return;
    await loadSessions(today: state.today, keepExisting: true);
  }
}

final cardioControllerProvider =
    NotifierProvider<CardioController, CardioState>(CardioController.new);
