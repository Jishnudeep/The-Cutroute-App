import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_exception.dart';
import '../../core/utils/uuid.dart';
import '../routines/routine_models.dart';
import '../routines/superset_logic.dart';
import 'active_workout_logic.dart';
import 'dropset_logic.dart';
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
  final bool isSavingSet;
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
    this.isSavingSet = false,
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
    bool? isSavingSet,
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
      isSavingSet: isSavingSet ?? this.isSavingSet,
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
  bool _active = false;
  int _buildGen = 0;
  int _timerUserActionGen = 0;

  bool get _isMounted => ref.mounted && _active;

  @override
  FutureOr<ActiveWorkoutState?> build() {
    final gen = ++_buildGen;
    _active = true;
    _pendingSetClientId = null;
    ref.onDispose(() {
      if (_buildGen == gen) {
        _active = false;
      }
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

  List<SupersetStepExercise> _toStepList(List<ExerciseProgress> exercises) => [
    for (final ep in exercises)
      SupersetStepExercise(
        supersetGroup: ep.exercise.supersetGroup,
        targetSets: ep.exercise.targetSets,
        mainSetsDone: countMainSets(ep.logged),
      ),
  ];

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

    final currentIdx = resumeExerciseIndex(_toStepList(progressList));
    final currentProg = progressList[currentIdx];
    final currentSet = countMainSets(currentProg.logged) + 1;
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
    final loggedMains = mainSetsOnly(prog.logged);
    if (loggedMains.isNotEmpty) {
      final last = loggedMains.last;
      return (weight: last.weightKg, reps: last.reps);
    }
    if (prog.previous != null) {
      final prevMains = mainSetsOnly(prog.previous!.sets);
      if (prevMains.isNotEmpty) {
        final lastPrev = prevMains.last;
        return (weight: lastPrev.weightKg, reps: lastPrev.reps);
      }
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
    final currentSet = countMainSets(targetProg.logged) + 1;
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
    _timerUserActionGen++;
    _timer.add(deltaSeconds);
  }

  void skipRest() {
    _timerUserActionGen++;
    _timer.stop();
  }

  ({int exerciseIndex, int setIndex, LoggedSet set})? _findSetByClientId(
    List<ExerciseProgress> exercises,
    String clientId,
  ) {
    for (var i = 0; i < exercises.length; i++) {
      final logged = exercises[i].logged;
      for (var j = 0; j < logged.length; j++) {
        if (logged[j].clientId == clientId) {
          return (exerciseIndex: i, setIndex: j, set: logged[j]);
        }
      }
    }
    return null;
  }

  Future<void> logSet() async {
    if (!_isMounted) return;
    final current = state.value;
    if (current == null || current.isLogging || current.isSavingSet) return;

    final gen = _buildGen;
    final sessionId = current.session.id;
    final loggedExIndex = current.currentIndex;
    final loggedSetNumber = current.currentSet;
    final loggedWeight = current.weightKg;
    final loggedReps = current.reps;
    final loggedRest = current.rest;

    final repo = ref.read(workoutRepositoryProvider);
    final prog = current.exercises[loggedExIndex];
    final ex = prog.exercise;

    // Reuse pending client_id on retry or create new one
    final setClientId = _pendingSetClientId ?? generateUuidV4();
    _pendingSetClientId = setClientId;

    final normalizedGroups = normalizeSupersetGroups([
      for (final ep in current.exercises) ep.exercise.supersetGroup,
    ]);
    final loggedSupersetGroup = normalizedGroups[loggedExIndex];

    final draftSet = LoggedSet(
      clientId: setClientId,
      exerciseId: ex.exerciseId,
      setNumber: loggedSetNumber,
      dropIndex: 0,
      supersetGroup: loggedSupersetGroup,
      reps: loggedReps,
      weightKg: loggedWeight,
      restSeconds: 60,
    );

    // Optimistic state calculation using post-log main set counts.
    final updatedLogged = [...prog.logged, draftSet];
    final updatedExercises = [...current.exercises];
    updatedExercises[loggedExIndex] = prog.copyWith(logged: updatedLogged);

    final step = nextExerciseAfterSet(
      exercises: _toStepList(updatedExercises),
      loggedIndex: loggedExIndex,
    );
    final restSecondsToSend = step.shouldRest ? 60 : 0;
    final loggedSet = LoggedSet(
      clientId: setClientId,
      exerciseId: ex.exerciseId,
      setNumber: loggedSetNumber,
      dropIndex: 0,
      supersetGroup: loggedSupersetGroup,
      reps: loggedReps,
      weightKg: loggedWeight,
      restSeconds: restSecondsToSend,
    );
    updatedExercises[loggedExIndex] = prog.copyWith(
      logged: [...prog.logged, loggedSet],
    );

    final nextIndex = step.index;
    final nextProg = updatedExercises[nextIndex];
    final nextSet = countMainSets(nextProg.logged) + 1;
    double nextWeight = loggedWeight;
    int nextReps = loggedReps;

    if (nextIndex != loggedExIndex) {
      final prefill = _calculatePrefill(nextProg);
      nextWeight = prefill.weight;
      nextReps = prefill.reps;
    }

    // Start or stop rest timer, capturing enough state to restore on failure.
    final timerGenAtLog = _timerUserActionGen;
    final wasRestActive = _timer.isActive;
    final prevRemainingSeconds = wasRestActive ? _timer.remainingSeconds : 0;
    final prevTotalSeconds = wasRestActive ? _timer.totalSeconds : 60;
    final timerAttemptAt = DateTime.now();

    if (step.shouldRest) {
      _timer.start(60);
    } else {
      _timer.stop();
    }

    // Set optimistic state
    state = AsyncData(
      current.copyWith(
        exercises: updatedExercises,
        currentIndex: nextIndex,
        currentSet: nextSet,
        weightKg: nextWeight,
        reps: nextReps,
        rest: RestState(
          isActive: _timer.isActive,
          remainingSeconds: _timer.remainingSeconds,
          totalSeconds: _timer.totalSeconds,
        ),
        isLogging: true,
        error: null,
      ),
    );

    try {
      final savedSet = await repo.logSet(sessionId, loggedSet);
      if (!_isMounted || gen != _buildGen) return;
      final updatedState = state.value;
      if (updatedState == null || updatedState.session.id != sessionId) return;
      // Success! Clear pending client_id and reflect what the server stored.
      _pendingSetClientId = null;
      final exList = [
        for (final ep in updatedState.exercises)
          ep.copyWith(
            logged: [
              for (final s in ep.logged)
                if (s.clientId == setClientId) savedSet else s,
            ],
          ),
      ];
      state = AsyncData(
        updatedState.copyWith(exercises: exList, isLogging: false, error: null),
      );
    } catch (e) {
      debugPrint('Log set failed: $e');
      if (!_isMounted || gen != _buildGen) return;
      final latest = state.value;
      if (latest == null || latest.session.id != sessionId) return;

      var nextRest = latest.rest;
      if (_timerUserActionGen == timerGenAtLog) {
        if (wasRestActive) {
          final elapsed = DateTime.now().difference(timerAttemptAt).inSeconds;
          final restored = prevRemainingSeconds - (elapsed > 0 ? elapsed : 0);
          if (restored > 0) {
            _timer.start(restored);
            nextRest = RestState(
              isActive: _timer.isActive,
              remainingSeconds: _timer.remainingSeconds,
              totalSeconds: _timer.totalSeconds,
            );
          } else {
            if (step.shouldRest) {
              _timer.stop();
            }
            nextRest = RestState(
              isActive: false,
              remainingSeconds: 0,
              totalSeconds: prevTotalSeconds,
            );
          }
        } else {
          if (step.shouldRest) {
            _timer.stop();
          }
          nextRest = loggedRest;
        }
      }

      // Roll back only our own optimistic set against the latest state.
      final rolledBackExercises = [
        for (final ep in latest.exercises)
          ep.copyWith(
            logged: [
              for (final s in ep.logged)
                if (s.clientId != setClientId) s,
            ],
          ),
      ];
      final keepLatestSteppers = latest.currentIndex == loggedExIndex;
      state = AsyncData(
        latest.copyWith(
          exercises: rolledBackExercises,
          currentIndex: loggedExIndex,
          currentSet: loggedSetNumber,
          weightKg: keepLatestSteppers ? latest.weightKg : loggedWeight,
          reps: keepLatestSteppers ? latest.reps : loggedReps,
          rest: nextRest,
          isLogging: false,
          error: e,
        ),
      );
    }
  }

  Future<bool> updateSet(String clientId, double weightKg, int reps) async {
    if (!_isMounted) return false;
    final current = state.value;
    if (current == null || current.isLogging || current.isSavingSet) {
      return false;
    }
    final found = _findSetByClientId(current.exercises, clientId);
    final setId = found?.set.id;
    if (found == null || setId == null) return false;

    final gen = _buildGen;
    final sessionId = current.session.id;
    final oldWeight = found.set.weightKg;
    final oldReps = found.set.reps;
    final repo = ref.read(workoutRepositoryProvider);

    state = AsyncData(current.copyWith(isSavingSet: true));

    try {
      final updated = await repo.updateSet(
        sessionId,
        setId,
        weightKg: weightKg,
        reps: reps,
      );
      if (!_isMounted || gen != _buildGen) return false;
      final latest = state.value;
      if (latest == null || latest.session.id != sessionId) return false;

      var foundAny = false;
      final exList = <ExerciseProgress>[];
      for (final ep in latest.exercises) {
        var changed = false;
        final nextLogged = <LoggedSet>[];
        for (final s in ep.logged) {
          if (s.clientId == clientId) {
            changed = true;
            foundAny = true;
            nextLogged.add(updated);
          } else {
            nextLogged.add(s);
          }
        }
        exList.add(changed ? ep.copyWith(logged: nextLogged) : ep);
      }
      if (!foundAny) {
        state = AsyncData(latest.copyWith(isSavingSet: false));
        return false;
      }

      final currentMains = mainSetsOnly(
        latest.exercises[latest.currentIndex].logged,
      );
      final isLastOfCurrent =
          currentMains.isNotEmpty && currentMains.last.clientId == clientId;
      final steppersMatchOld =
          latest.weightKg == oldWeight && latest.reps == oldReps;
      final followSteppers = isLastOfCurrent && steppersMatchOld;

      state = AsyncData(
        latest.copyWith(
          exercises: exList,
          weightKg: followSteppers ? updated.weightKg : latest.weightKg,
          reps: followSteppers ? updated.reps : latest.reps,
          isSavingSet: false,
        ),
      );
      return true;
    } catch (_) {
      if (_isMounted && gen == _buildGen) {
        final latest = state.value;
        if (latest != null && latest.session.id == sessionId) {
          state = AsyncData(latest.copyWith(isSavingSet: false));
        }
      }
      rethrow;
    }
  }

  Future<bool> deleteSet(String clientId) async {
    if (!_isMounted) return false;
    final current = state.value;
    if (current == null || current.isLogging || current.isSavingSet) {
      return false;
    }
    final found = _findSetByClientId(current.exercises, clientId);
    final setId = found?.set.id;
    if (found == null || setId == null) return false;

    final gen = _buildGen;
    final sessionId = current.session.id;
    final repo = ref.read(workoutRepositoryProvider);

    state = AsyncData(current.copyWith(isSavingSet: true));

    void clearBusyIfSame() {
      if (_isMounted && gen == _buildGen) {
        final latest = state.value;
        if (latest != null && latest.session.id == sessionId) {
          state = AsyncData(latest.copyWith(isSavingSet: false));
        }
      }
    }

    try {
      final remainingFromServer = await repo.deleteSet(sessionId, setId);
      if (!_isMounted || gen != _buildGen) return false;
      final latest = state.value;
      if (latest == null || latest.session.id != sessionId) return false;

      if (_pendingSetClientId != null &&
          remainingFromServer.any((s) => s.clientId == _pendingSetClientId)) {
        _pendingSetClientId = null;
      }

      final latestFound = _findSetByClientId(latest.exercises, clientId);
      if (latestFound == null) {
        state = AsyncData(latest.copyWith(isSavingSet: false));
        return false;
      }

      final deletedExIdx = latestFound.exerciseIndex;
      final byId = <String, LoggedSet>{
        for (final s in remainingFromServer)
          if (s.id != null) s.id!: s,
      };
      final knownIds = <String>{};

      final updatedExercises = <ExerciseProgress>[];
      for (var i = 0; i < latest.exercises.length; i++) {
        final ep = latest.exercises[i];
        final nextLogged = <LoggedSet>[];
        for (final s in ep.logged) {
          if (s.clientId == clientId) continue;
          final sId = s.id;
          if (sId != null && byId.containsKey(sId)) {
            knownIds.add(sId);
            nextLogged.add(byId[sId]!);
          } else {
            nextLogged.add(s);
          }
        }
        updatedExercises.add(ep.copyWith(logged: nextLogged));
      }

      final extras = <LoggedSet>[
        for (final s in remainingFromServer)
          if (s.id == null || !knownIds.contains(s.id)) s,
      ];
      if (extras.isNotEmpty) {
        final target = updatedExercises[deletedExIdx];
        final merged = [...target.logged, ...extras]
          ..sort((a, b) {
            final bySet = a.setNumber.compareTo(b.setNumber);
            return bySet != 0 ? bySet : a.dropIndex.compareTo(b.dropIndex);
          });
        updatedExercises[deletedExIdx] = target.copyWith(logged: merged);
      }

      final newCurrentSet =
          countMainSets(updatedExercises[latest.currentIndex].logged) + 1;
      state = AsyncData(
        latest.copyWith(
          exercises: updatedExercises,
          currentSet: newCurrentSet,
          isSavingSet: false,
        ),
      );
      return true;
    } on ApiException catch (e) {
      if (e.statusCode != 404) {
        clearBusyIfSame();
        rethrow;
      }
      final WorkoutSession? activeSession;
      try {
        activeSession = await repo.active();
      } catch (_) {
        clearBusyIfSame();
        rethrow;
      }
      if (!_isMounted || gen != _buildGen) return false;
      final latest = state.value;
      if (latest == null || latest.session.id != sessionId) return false;
      if (activeSession == null || activeSession.id != sessionId) {
        state = AsyncData(latest.copyWith(isSavingSet: false));
        rethrow;
      }
      if (_pendingSetClientId != null &&
          activeSession.sets.any((s) => s.clientId == _pendingSetClientId)) {
        _pendingSetClientId = null;
      }
      final updatedExercises = [
        for (final ep in latest.exercises)
          ep.copyWith(
            logged: activeSession.sets
                .where((s) => s.exerciseId == ep.exercise.exerciseId)
                .toList(),
          ),
      ];
      final newCurrentSet =
          countMainSets(updatedExercises[latest.currentIndex].logged) + 1;
      state = AsyncData(
        latest.copyWith(
          session: activeSession,
          exercises: updatedExercises,
          currentSet: newCurrentSet,
          isSavingSet: false,
        ),
      );
      if (activeSession.sets.any((s) => s.id == setId)) {
        rethrow;
      }
      return true;
    } catch (_) {
      clearBusyIfSame();
      rethrow;
    }
  }

  /// Reloads "last time" sets for [exerciseId] and applies them to every
  /// entry for that exercise in the current workout. No-op when no workout is
  /// active, or if the workout is finished or reset while loading. A failed
  /// reload keeps the old value and does not throw.
  Future<void> reloadPrevious(String exerciseId) async {
    if (!_isMounted) return;
    final current = state.value;
    if (current == null) return;
    if (!current.exercises.any((ep) => ep.exercise.exerciseId == exerciseId)) {
      return;
    }

    final gen = _buildGen;
    final sessionId = current.session.id;
    final repo = ref.read(workoutRepositoryProvider);

    final PreviousSets? fetched;
    try {
      fetched = await repo.previous(exerciseId);
    } catch (_) {
      return;
    }
    if (!_isMounted || gen != _buildGen) return;
    final latest = state.value;
    if (latest == null || latest.session.id != sessionId) return;

    final updatedExercises = [
      for (final ep in latest.exercises)
        if (ep.exercise.exerciseId == exerciseId)
          ExerciseProgress(
            exercise: ep.exercise,
            previous: fetched,
            logged: ep.logged,
          )
        else
          ep,
    ];
    state = AsyncData(latest.copyWith(exercises: updatedExercises));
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
