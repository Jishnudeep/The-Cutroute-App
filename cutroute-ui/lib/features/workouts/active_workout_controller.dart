import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/uuid.dart';
import '../routines/routine_models.dart';
import 'rest_timer.dart';
import 'workout_models.dart';
import 'workout_repository.dart';

export '../../core/utils/uuid.dart' show generateUuidV4;

class RestState {
  final bool isActive;
  final int remainingSeconds;
  final int totalSeconds;

  const RestState({
    this.isActive = false,
    this.remainingSeconds = 0,
    this.totalSeconds = 60,
  });

  RestState copyWith({
    bool? isActive,
    int? remainingSeconds,
    int? totalSeconds,
  }) {
    return RestState(
      isActive: isActive ?? this.isActive,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      totalSeconds: totalSeconds ?? this.totalSeconds,
    );
  }
}

class ExerciseProgress {
  final RoutineExercise exercise;
  final PreviousSets? previous;
  final List<LoggedSet> logged;

  const ExerciseProgress({
    required this.exercise,
    this.previous,
    this.logged = const [],
  });

  ExerciseProgress copyWith({
    RoutineExercise? exercise,
    PreviousSets? previous,
    List<LoggedSet>? logged,
  }) {
    return ExerciseProgress(
      exercise: exercise ?? this.exercise,
      previous: previous ?? this.previous,
      logged: logged ?? this.logged,
    );
  }
}

class ActiveWorkoutState {
  final WorkoutSession session;
  final List<ExerciseProgress> exercises;
  final int currentIndex;
  final int currentSet;
  final double weightKg;
  final int reps;
  final RestState rest;
  final bool isLogging;
  final Object? error;

  const ActiveWorkoutState({
    required this.session,
    required this.exercises,
    required this.currentIndex,
    required this.currentSet,
    required this.weightKg,
    required this.reps,
    required this.rest,
    this.isLogging = false,
    this.error,
  });

  ActiveWorkoutState copyWith({
    WorkoutSession? session,
    List<ExerciseProgress>? exercises,
    int? currentIndex,
    int? currentSet,
    double? weightKg,
    int? reps,
    RestState? rest,
    bool? isLogging,
    Object? error = _sentinel,
  }) {
    return ActiveWorkoutState(
      session: session ?? this.session,
      exercises: exercises ?? this.exercises,
      currentIndex: currentIndex ?? this.currentIndex,
      currentSet: currentSet ?? this.currentSet,
      weightKg: weightKg ?? this.weightKg,
      reps: reps ?? this.reps,
      rest: rest ?? this.rest,
      isLogging: isLogging ?? this.isLogging,
      error: identical(error, _sentinel) ? this.error : error,
    );
  }
}

const Object _sentinel = Object();

final restTimerProvider = Provider<RestTimer>((ref) {
  final timer = RestTimer();
  ref.onDispose(() => timer.dispose());
  return timer;
});

class StartWorkoutResult {
  final WorkoutSession? conflictingSession;
  final bool didStart;

  const StartWorkoutResult._({this.conflictingSession, required this.didStart});

  const StartWorkoutResult.started() : this._(didStart: true);
  const StartWorkoutResult.conflict(WorkoutSession session)
    : this._(conflictingSession: session, didStart: false);
  const StartWorkoutResult.error() : this._(didStart: false);

  bool get hasConflict => conflictingSession != null;
}

final activeWorkoutControllerProvider =
    AsyncNotifierProvider<ActiveWorkoutController, ActiveWorkoutState?>(() {
      return ActiveWorkoutController();
    });

class ActiveWorkoutController extends AsyncNotifier<ActiveWorkoutState?> {
  StreamSubscription<int>? _timerSubscription;
  String? _pendingSetClientId;
  String? _pendingStartClientId;
  String? _pendingStartRoutineId;
  Routine? _lastRoutine;
  WorkoutSession? _lastResumeSession;
  String? _pendingDiscardSessionId;

  @override
  FutureOr<ActiveWorkoutState?> build() {
    ref.onDispose(() {
      _timerSubscription?.cancel();
    });
    return null;
  }

  RestTimer get _timer => ref.read(restTimerProvider);

  void _wireTimer() {
    _timerSubscription?.cancel();
    _timerSubscription = _timer.stream.listen((remaining) {
      final current = state.value;
      if (current != null) {
        state = AsyncData(
          current.copyWith(
            rest: RestState(
              isActive: _timer.isActive,
              remainingSeconds: remaining,
              totalSeconds: _timer.totalSeconds,
            ),
          ),
        );
      }
    });
  }

  Future<StartWorkoutResult> start(
    Routine routine, {
    VoidCallback? onReadyToNavigate,
  }) async {
    _lastRoutine = routine;
    _lastResumeSession = null;
    _pendingDiscardSessionId = null;
    _pendingSetClientId = null;
    if (_pendingStartRoutineId != routine.id) {
      _pendingStartClientId = null;
      _pendingStartRoutineId = routine.id;
    }
    state = const AsyncLoading();
    final repo = ref.read(workoutRepositoryProvider);

    var navigated = false;
    void navigateOnce() {
      if (!navigated) {
        navigated = true;
        onReadyToNavigate?.call();
      }
    }

    try {
      final activeSession = await repo.active();
      if (activeSession != null && activeSession.routineId != routine.id) {
        state = const AsyncData(null);
        return StartWorkoutResult.conflict(activeSession);
      }

      navigateOnce();
      await _activateSession(repo, routine, existingSession: activeSession);
      return const StartWorkoutResult.started();
    } catch (e, st) {
      state = AsyncError(e, st);
      navigateOnce();
      return const StartWorkoutResult.error();
    }
  }

  Future<void> resume(Routine routine, WorkoutSession session) async {
    _lastRoutine = routine;
    _lastResumeSession = session;
    _pendingDiscardSessionId = null;
    _pendingSetClientId = null;
    _pendingStartClientId = null;
    _pendingStartRoutineId = null;
    state = const AsyncLoading();
    final repo = ref.read(workoutRepositoryProvider);

    try {
      await _activateSession(repo, routine, existingSession: session);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> discardAndStart(
    String sessionIdToDiscard,
    Routine routine,
  ) async {
    _lastRoutine = routine;
    _lastResumeSession = null;
    _pendingDiscardSessionId = sessionIdToDiscard;
    _pendingSetClientId = null;
    if (_pendingStartRoutineId != routine.id) {
      _pendingStartClientId = null;
      _pendingStartRoutineId = routine.id;
    }
    state = const AsyncLoading();
    final repo = ref.read(workoutRepositoryProvider);

    try {
      await repo.discard(sessionIdToDiscard);
      _pendingDiscardSessionId = null;
      await _activateSession(repo, routine);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<StartWorkoutResult?> retry() async {
    final routine = _lastRoutine;
    if (routine == null) return null;
    final discardSessionId = _pendingDiscardSessionId;
    if (discardSessionId != null) {
      await discardAndStart(discardSessionId, routine);
      return state.hasError
          ? const StartWorkoutResult.error()
          : const StartWorkoutResult.started();
    }
    final resumeSession = _lastResumeSession;
    if (resumeSession != null) {
      await resume(routine, resumeSession);
      return state.hasError
          ? const StartWorkoutResult.error()
          : const StartWorkoutResult.started();
    }
    return start(routine);
  }

  Future<void> _activateSession(
    WorkoutRepository repo,
    Routine routine, {
    WorkoutSession? existingSession,
  }) async {
    final WorkoutSession session;
    if (existingSession != null) {
      session = existingSession;
      _pendingStartClientId = null;
      _pendingStartRoutineId = null;
    } else {
      if (_pendingStartRoutineId != routine.id) {
        _pendingStartClientId = null;
        _pendingStartRoutineId = routine.id;
      }
      final startClientId = _pendingStartClientId ?? generateUuidV4();
      _pendingStartClientId = startClientId;
      _pendingStartRoutineId = routine.id;
      session = await repo.start(
        clientId: startClientId,
        routineId: routine.id,
      );
      _pendingStartClientId = null;
      _pendingStartRoutineId = null;
    }

    final previousList = await Future.wait(
      routine.exercises.map((ex) async {
        try {
          return await repo.previous(ex.exerciseId);
        } catch (_) {
          return null;
        }
      }),
    );

    final progressList = <ExerciseProgress>[];
    for (var i = 0; i < routine.exercises.length; i++) {
      final ex = routine.exercises[i];
      final loggedForEx = session.sets
          .where((s) => s.exerciseId == ex.exerciseId)
          .toList();
      progressList.add(
        ExerciseProgress(
          exercise: ex,
          previous: previousList[i],
          logged: loggedForEx,
        ),
      );
    }

    if (progressList.isEmpty) {
      throw StateError('Routine has no exercises');
    }

    var currentIdx = progressList.indexWhere(
      (p) => p.logged.length < p.exercise.targetSets,
    );
    if (currentIdx == -1) currentIdx = 0;

    final currentProg = progressList[currentIdx];
    final currentSet = currentProg.logged.length + 1;
    final prefill = _calculatePrefill(currentProg);

    _wireTimer();

    state = AsyncData(
      ActiveWorkoutState(
        session: session,
        exercises: progressList,
        currentIndex: currentIdx,
        currentSet: currentSet,
        weightKg: prefill.weight,
        reps: prefill.reps,
        rest: RestState(
          isActive: _timer.isActive,
          remainingSeconds: _timer.remainingSeconds,
          totalSeconds: _timer.totalSeconds,
        ),
      ),
    );
  }

  ({double weight, int reps}) _calculatePrefill(ExerciseProgress prog) {
    if (prog.logged.isNotEmpty) {
      final last = prog.logged.last;
      return (weight: last.weightKg, reps: last.reps);
    }
    if (prog.previous != null && prog.previous!.sets.isNotEmpty) {
      final lastPrev = prog.previous!.sets.last;
      return (weight: lastPrev.weightKg, reps: lastPrev.reps);
    }
    return (
      weight: prog.exercise.startWeightKg ?? 20.0,
      reps: prog.exercise.targetRepsMin ?? 10,
    );
  }

  void adjustWeight(double delta) {
    final current = state.value;
    if (current == null) return;
    final clamped = (current.weightKg + delta).clamp(0.0, 1000.0);
    state = AsyncData(current.copyWith(weightKg: clamped));
  }

  void setWeight(double weight) {
    if (!weight.isFinite) return;
    final current = state.value;
    if (current == null) return;
    final clamped = weight.clamp(0.0, 1000.0);
    state = AsyncData(current.copyWith(weightKg: clamped));
  }

  void adjustReps(int delta) {
    final current = state.value;
    if (current == null) return;
    final clamped = (current.reps + delta).clamp(0, 100);
    state = AsyncData(current.copyWith(reps: clamped));
  }

  void setReps(int reps) {
    final current = state.value;
    if (current == null) return;
    final clamped = reps.clamp(0, 100);
    state = AsyncData(current.copyWith(reps: clamped));
  }

  void jumpTo(int index) {
    final current = state.value;
    if (current == null || index < 0 || index >= current.exercises.length) {
      return;
    }
    final targetProg = current.exercises[index];
    final currentSet = targetProg.logged.length + 1;
    final prefill = _calculatePrefill(targetProg);

    state = AsyncData(
      current.copyWith(
        currentIndex: index,
        currentSet: currentSet,
        weightKg: prefill.weight,
        reps: prefill.reps,
      ),
    );
  }

  void adjustRestTime(int deltaSeconds) {
    _timer.add(deltaSeconds);
  }

  void skipRest() {
    _timer.stop();
  }

  Future<void> logSet() async {
    final current = state.value;
    if (current == null || current.isLogging) return;

    final repo = ref.read(workoutRepositoryProvider);
    final prog = current.exercises[current.currentIndex];
    final ex = prog.exercise;

    // Reuse pending client_id on retry or create new one
    final setClientId = _pendingSetClientId ?? generateUuidV4();
    _pendingSetClientId = setClientId;

    final loggedSet = LoggedSet(
      clientId: setClientId,
      exerciseId: ex.exerciseId,
      setNumber: current.currentSet,
      reps: current.reps,
      weightKg: current.weightKg,
      restSeconds: 60,
    );

    // Optimistic state calculation
    final updatedLogged = [...prog.logged, loggedSet];
    final updatedExercises = [...current.exercises];
    updatedExercises[current.currentIndex] = prog.copyWith(
      logged: updatedLogged,
    );

    int nextIndex = current.currentIndex;
    int nextSet = current.currentSet + 1;
    double nextWeight = current.weightKg;
    int nextReps = current.reps;

    if (nextSet > ex.targetSets && nextIndex < updatedExercises.length - 1) {
      nextIndex++;
      final nextProg = updatedExercises[nextIndex];
      nextSet = nextProg.logged.length + 1;
      final prefill = _calculatePrefill(nextProg);
      nextWeight = prefill.weight;
      nextReps = prefill.reps;
    }

    // Start rest timer
    final wasRestActive = _timer.isActive;
    _timer.start(60);

    // Set optimistic state
    state = AsyncData(
      current.copyWith(
        exercises: updatedExercises,
        currentIndex: nextIndex,
        currentSet: nextSet,
        weightKg: nextWeight,
        reps: nextReps,
        isLogging: true,
        error: null,
      ),
    );

    try {
      final savedSet = await repo.logSet(current.session.id, loggedSet);
      // Success! Clear pending client_id and reflect what the server stored.
      _pendingSetClientId = null;
      final updatedState = state.value;
      if (updatedState != null &&
          updatedState.session.id == current.session.id) {
        final exList = [...updatedState.exercises];
        final exProg = exList[current.currentIndex];
        exList[current.currentIndex] = exProg.copyWith(
          logged: [
            for (final s in exProg.logged)
              if (s.clientId == setClientId) savedSet else s,
          ],
        );
        state = AsyncData(
          updatedState.copyWith(
            exercises: exList,
            isLogging: false,
            error: null,
          ),
        );
      }
    } catch (e) {
      debugPrint('Log set failed: $e');
      if (!wasRestActive) {
        _timer.stop();
      }
      // Rollback optimistic set add and keep any stepper edits the user made.
      final latest = state.value;
      final keepLatestSteppers =
          latest != null && latest.currentIndex == current.currentIndex;
      state = AsyncData(
        current.copyWith(
          weightKg: keepLatestSteppers ? latest.weightKg : current.weightKg,
          reps: keepLatestSteppers ? latest.reps : current.reps,
          rest: wasRestActive && latest != null ? latest.rest : current.rest,
          isLogging: false,
          error: e,
        ),
      );
    }
  }

  Future<FinishResult> finish() async {
    final current = state.value;
    if (current == null) {
      throw StateError('No active workout to finish');
    }
    _timer.stop();
    final repo = ref.read(workoutRepositoryProvider);
    final result = await repo.finish(current.session.id);
    _lastRoutine = null;
    _lastResumeSession = null;
    _pendingDiscardSessionId = null;
    _pendingSetClientId = null;
    _pendingStartClientId = null;
    _pendingStartRoutineId = null;
    state = const AsyncData(null);
    return result;
  }

  Future<void> discard() async {
    final current = state.value;
    if (current == null) return;
    _timer.stop();
    final repo = ref.read(workoutRepositoryProvider);
    await repo.discard(current.session.id);
    _lastRoutine = null;
    _lastResumeSession = null;
    _pendingDiscardSessionId = null;
    _pendingSetClientId = null;
    _pendingStartClientId = null;
    _pendingStartRoutineId = null;
    state = const AsyncData(null);
  }
}
