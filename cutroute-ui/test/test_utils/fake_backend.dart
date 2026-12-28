import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// One fake person on the fake server: their own routines and open workout.
class FakeUser {
  final String email;
  final String accessToken;
  final List<Map<String, dynamic>> routines;
  final List<Map<String, dynamic>> meals;
  final List<Map<String, dynamic>> cardioSessions;
  final List<Map<String, dynamic>> steps;
  final List<Map<String, dynamic>> reviews;
  int? reviewQuotaRemaining;
  final List<Map<String, dynamic>> workoutSessions;
  final List<Map<String, dynamic>> weightLogs;
  Map<String, dynamic>? weightTrendOverride;
  Map<String, dynamic>? workoutStatsOverride;
  final List<Map<String, dynamic>> liftsList;
  final Map<String, List<Map<String, dynamic>>> exerciseHistory;
  final Set<String> workoutCalendarDates;
  Map<String, dynamic> profile;
  Map<String, dynamic>? targets;
  Map<String, dynamic>? activeSession;

  /// What `/api/workouts/recovery` returns for this person (empty = the
  /// backend's "all 16 groups, never trained" answer is not simulated).
  final List<Map<String, dynamic>> recovery;

  FakeUser({
    required this.email,
    required this.accessToken,
    List<Map<String, dynamic>>? routines,
    List<Map<String, dynamic>>? meals,
    List<Map<String, dynamic>>? cardioSessions,
    List<Map<String, dynamic>>? steps,
    List<Map<String, dynamic>>? reviews,
    this.reviewQuotaRemaining,
    List<Map<String, dynamic>>? workoutSessions,
    List<Map<String, dynamic>>? weightLogs,
    this.weightTrendOverride,
    this.workoutStatsOverride,
    List<Map<String, dynamic>>? liftsList,
    Map<String, List<Map<String, dynamic>>>? exerciseHistory,
    Set<String>? workoutCalendarDates,
    Map<String, dynamic>? profile,
    this.targets,
    List<Map<String, dynamic>>? recovery,
    this.activeSession,
  }) : routines = routines ?? [],
       meals = meals ?? [],
       cardioSessions = cardioSessions ?? [],
       steps = steps ?? [],
       reviews = reviews ?? [],
       workoutSessions = workoutSessions ?? [],
       weightLogs = weightLogs ?? [],
       liftsList = liftsList ?? [],
       exerciseHistory = exerciseHistory ?? {},
       workoutCalendarDates = workoutCalendarDates ?? {},
       profile = {'email': email, 'onboarding_completed': true, ...?profile},
       recovery = recovery ?? [];
}

/// A stand-in for the backend that answers by whoever the bearer token
/// belongs to, so tests can sign in as two different people. Never touches a
/// real network.
class FakeBackend implements HttpClientAdapter {
  final Map<String, FakeUser> usersByEmail;

  /// Every `Authorization` header seen on `/api/auth/signout`.
  final List<String?> signOutAuthHeaders = [];

  /// The exercise catalogue answered by `GET /api/exercises`.
  final List<Map<String, dynamic>> exercises = [
    {'id': 'ex-bench', 'name': 'Bench Press', 'muscle_group': 'chest'},
    {'id': 'ex-squat', 'name': 'Squat', 'muscle_group': 'quads'},
  ];

  /// Request bodies seen on `POST /api/routines`, `PUT /api/routines/{id}`
  /// and ids seen on `DELETE /api/routines/{id}`.
  final List<Map<String, dynamic>> createBodies = [];
  final List<Map<String, dynamic>> updateBodies = [];
  final List<String> deletedIds = [];

  /// When set, `POST /api/routines` waits for this before answering.
  Completer<void>? holdCreate;

  /// When true, saving a routine answers a FastAPI 422 body (a list of
  /// problems) instead of saving.
  bool failRoutineSaveWith422 = false;

  /// When true, `DELETE /api/routines/{id}` answers 500.
  bool failRoutineDelete = false;

  /// When true, `DELETE /api/routines/{id}` answers 404.
  bool failRoutineDelete404 = false;

  /// Profile & calorie plan test hooks.
  bool failProfileGet = false;
  bool failProfileUpdate = false;
  int failProfileUpdateStatus = 500;
  String failProfileUpdateDetail = 'boom';
  int? failCalculatePlanStatus;
  String? failCalculatePlanDetail;
  Completer<void>? holdProfileGet;
  Completer<void>? holdProfileUpdate;
  Completer<void>? holdCalculatePlan;
  bool calculatePlanFloorApplied = false;
  int calculatePlanCallCount = 0;
  final List<Map<String, dynamic>> profileUpdateBodies = [];

  /// Request bodies seen on `POST /api/exercises`.
  final List<Map<String, dynamic>> exerciseCreateBodies = [];

  int _nextRoutine = 1;
  int _nextExercise = 1;

  /// `hang`: the sign-out request never answers (until it is cancelled).
  /// `fail`: it answers 500.
  bool hangSignOut = false;
  bool failSignOut = false;

  /// Meal test hooks.
  bool failMealsGet = false;
  bool failDailyMeals = false;
  Completer<void>? holdDailyMeals;
  final List<int> dailyMealsDaysQueries = [];
  bool failMealsSave = false;
  bool failMealDelete = false;
  bool failRecentMeals = false;
  bool dropNextMealCreateResponse = false;
  Completer<void>? holdMealCreate;
  final Map<String, Completer<void>> holdMealsByDate = {};
  final List<Map<String, dynamic>> mealCreateBodies = [];
  final List<Map<String, dynamic>> mealUpdateBodies = [];
  final List<String> mealsGetDates = [];
  final List<String> mealSummaryDates = [];

  /// Meal estimate test hooks.
  int mealEstimateStatus = 200;
  String? mealEstimateErrorDetail;
  Map<String, dynamic>? mealEstimateResponse;
  Completer<void>? holdMealEstimate;
  bool failMealEstimateOffline = false;
  bool failMealEstimateTimeout = false;
  bool failMealEstimate401Once = false;
  final List<Map<String, dynamic>> mealEstimateBodies = [];
  int _nextMeal = 1;
  int _mealClockTick = 0;

  /// Cardio & steps test hooks.
  bool failCardioSessionsGet = false;
  bool failCardioSave = false;
  bool failCardioDelete = false;
  bool failStepsGet = false;
  bool failStepsSave = false;
  bool dropNextCardioCreateResponse = false;
  Completer<void>? holdCardioSessionsGet;
  Completer<void>? holdStepsGet;
  Completer<void>? holdCardioCreate;
  Completer<void>? holdStepsSave;
  final List<Map<String, dynamic>> cardioCreateBodies = [];
  final List<String> cardioDeletedIds = [];
  final List<Map<String, dynamic>> stepsSaveBodies = [];
  final List<int> cardioSessionsDaysQueries = [];
  final List<int> cardioStepsDaysQueries = [];
  int _nextCardio = 1;
  int _nextSteps = 1;
  int _cardioClockTick = 0;
  DateTime? serverTodayOverride;

  /// AI reviews test hooks.
  bool failReviewsGet = false;
  bool failReviewQuota = false;
  int reviewDailyLimit = 10;
  int reviewQuotaCallCount = 0;
  Completer<void>? holdReviewQuota;
  Completer<void>? holdReviewsGet;
  final List<int> reviewsDaysQueries = [];
  Completer<void>? holdReviewCreate;
  int? reviewCreateStatus;
  String? reviewCreateErrorDetail;
  bool failReviewCreateOffline = false;
  bool failReviewCreateTimeout = false;
  String Function(String type, String date, bool redo)? reviewTextBuilder;
  final List<Map<String, dynamic>> reviewCreateBodies = [];
  int _nextReview = 1;
  int _reviewClockTick = 0;

  /// Workout history, workout detail and lift history test hooks.
  bool failWorkoutCalendar = false;
  bool failWorkoutStats = false;
  bool failWorkoutActive = false;
  bool failWorkoutRecovery = false;
  bool failRoutinesGet = false;
  Completer<void>? holdRoutinesGet;
  int routinesGetCallCount = 0;
  bool filterEmptyWorkoutsInHistory = false;
  Completer<void>? holdWorkoutStart;
  Completer<void>? holdWorkoutStats;
  int workoutStartCallCount = 0;
  int workoutStatsCallCount = 0;
  final List<int> workoutStatsWeeksQueries = [];
  final List<String> workoutCalendarMonthQueries = [];
  final List<String> workoutDeleteCalls = [];
  bool failWorkoutDelete = false;
  Completer<void>? holdWorkoutDelete;
  int workoutHistoryCallCount = 0;
  int workoutRecoveryCallCount = 0;
  bool failWorkoutHistory = false;
  Completer<void>? holdWorkoutHistory;
  final List<String?> workoutHistoryMonthQueries = [];
  bool failWorkoutDetail = false;
  int? failWorkoutDetailStatus;
  Completer<void>? holdWorkoutDetail;
  int workoutDetailCallCount = 0;
  bool failWorkoutSetUpdate = false;
  int failWorkoutSetUpdateStatus = 500;
  Completer<void>? holdWorkoutSetUpdate;
  final List<({String sessionId, String setId, Map<String, dynamic> body})>
  workoutSetUpdateCalls = [];
  bool failWorkoutSetLog = false;
  int failWorkoutSetLogStatus = 500;
  Completer<void>? holdWorkoutSetLog;
  final List<({String sessionId, Map<String, dynamic> body})>
  workoutSetLogCalls = [];
  bool failWorkoutSetDelete = false;
  Completer<void>? holdWorkoutSetDelete;
  final List<({String sessionId, String setId})> workoutSetDeleteCalls = [];
  int _nextWorkoutSet = 1;
  Map<String, dynamic>? Function(String exerciseId)? previousBuilder;
  bool failLiftHistory = false;
  Completer<void>? holdLiftHistory;
  bool failLiftsList = false;
  Completer<void>? holdLiftsList;
  int liftsListCallCount = 0;
  final List<int> workoutHistoryDaysQueries = [];
  final List<int> liftHistoryLimitQueries = [];
  final List<String> workoutFinishCalls = [];

  /// What `finish` answers as `sets_logged`; null counts the main sets.
  int? finishSetsLogged;

  /// Weight & trend test hooks.
  bool failWeightTrend = false;
  bool failWeightHistory = false;
  Completer<void>? holdWeightTrend;
  Completer<void>? holdWeightHistory;
  int weightTrendCallCount = 0;
  int weightHistoryCallCount = 0;
  int weightLatestCallCount = 0;
  final List<int> weightHistoryDaysQueries = [];
  bool failWeightLog = false;
  Completer<void>? holdWeightLog;
  bool failWeightLatest = false;
  final List<Map<String, dynamic>> weightLogBodies = [];
  int _nextWeight = 1;
  int _weightClockTick = 0;

  FakeBackend(List<FakeUser> users)
    : usersByEmail = {for (final u in users) u.email: u};

  FakeUser? _userFor(RequestOptions options) {
    final header = options.headers['Authorization']?.toString();
    if (header == null || !header.startsWith('Bearer ')) return null;
    final token = header.substring(7);
    for (final u in usersByEmail.values) {
      if (u.accessToken == token) return u;
    }
    return null;
  }

  ResponseBody _json(Object? body, [int status = 200]) {
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    if (path == '/api/auth/signup') {
      final data = options.data as Map;
      final email = data['email'].toString();
      final user = usersByEmail.putIfAbsent(
        email,
        () => FakeUser(
          email: email,
          accessToken: 'tok-$email',
          profile: {'onboarding_completed': false},
        ),
      );
      return _json({
        'user_id': 'uid-$email',
        'email': email,
        'access_token': user.accessToken,
        'refresh_token': 'refresh-${user.accessToken}',
        'confirmation_required': false,
      });
    }
    if (path == '/api/auth/signin') {
      final data = options.data as Map;
      final user = usersByEmail[data['email']];
      if (user == null) return _json({'detail': 'Invalid'}, 401);
      return _json({
        'access_token': user.accessToken,
        'refresh_token': 'refresh-${user.accessToken}',
      });
    }
    if (path == '/api/auth/refresh') {
      final data = options.data as Map;
      final refresh = data['refresh_token']?.toString() ?? '';
      for (final u in usersByEmail.values) {
        if (refresh == 'refresh-${u.accessToken}') {
          return _json({
            'access_token': u.accessToken,
            'refresh_token': refresh,
          });
        }
      }
      return _json({'detail': 'Invalid refresh token'}, 401);
    }
    if (path == '/api/auth/signout') {
      signOutAuthHeaders.add(options.headers['Authorization']?.toString());
      if (hangSignOut) {
        await cancelFuture;
        throw DioException.requestCancelled(
          requestOptions: options,
          reason: 'cancelled',
        );
      }
      if (failSignOut) return _json({'detail': 'boom'}, 500);
      return ResponseBody.fromString('', 204);
    }
    final user = _userFor(options);
    if (user == null) return _json({'detail': 'Unauthorized'}, 401);
    switch (path) {
      case '/api/profiles/me':
        if (options.method == 'PUT') return _updateProfile(user, options);
        return _getProfile(user);
      case '/api/profiles/me/calculate-plan':
        if (options.method == 'POST') return _calculatePlan(user);
        return _json({'detail': 'Method not allowed'}, 405);
      case '/api/routines':
        if (options.method == 'POST') return _saveRoutine(user, options);
        routinesGetCallCount++;
        final holdRoutines = holdRoutinesGet;
        if (holdRoutines != null) await holdRoutines.future;
        if (failRoutinesGet) return _json({'detail': 'boom'}, 500);
        return _json({'data': user.routines});
      case '/api/exercises':
        if (options.method == 'POST') return _createExercise(options);
        final q = (options.queryParameters['q'] ?? '').toString().toLowerCase();
        return _json({
          'data': [
            for (final e in exercises)
              if ((e['name'] as String).toLowerCase().contains(q)) e,
          ],
        });
      case '/api/exercises/lifts':
        liftsListCallCount++;
        final hold = holdLiftsList;
        if (hold != null) await hold.future;
        if (failLiftsList) return _json({'detail': 'boom'}, 500);
        return _json(List<Map<String, dynamic>>.from(user.liftsList));
      case '/api/workouts/stats':
        workoutStatsCallCount++;
        final weeks =
            int.tryParse('${options.queryParameters['weeks'] ?? 12}') ?? 12;
        workoutStatsWeeksQueries.add(weeks);
        final hold = holdWorkoutStats;
        if (hold != null) await hold.future;
        if (failWorkoutStats) return _json({'detail': 'boom'}, 500);
        if (weeks < 1 || weeks > 53) {
          return _json({'detail': 'weeks must be between 1 and 53'}, 422);
        }
        if (user.workoutStatsOverride != null) {
          final override = Map<String, dynamic>.from(
            user.workoutStatsOverride!,
          );
          final allWeeks = (override['weeks'] as List? ?? const []);
          if (allWeeks.length > weeks) {
            override['weeks'] = allWeeks.sublist(allWeeks.length - weeks);
          }
          return _json(override);
        }
        final now = serverTodayOverride ?? DateTime.now();
        final monday = DateTime(
          now.year,
          now.month,
          now.day - (now.weekday - DateTime.monday),
        );
        return _json({
          'weeks': [
            for (var i = weeks - 1; i >= 0; i--)
              () {
                final ws = DateTime(
                  monday.year,
                  monday.month,
                  monday.day - 7 * i,
                );
                final y = ws.year.toString().padLeft(4, '0');
                final m = ws.month.toString().padLeft(2, '0');
                final d = ws.day.toString().padLeft(2, '0');
                return {
                  'week_start': '$y-$m-$d',
                  'volume_kg': 0.0,
                  'sets': 0,
                  'minutes': 0,
                  'sessions': 0,
                };
              }(),
          ],
          'last_7_days': {
            'volume_kg': 0.0,
            'sets': 0,
            'minutes': 0,
            'sessions': 0,
          },
          'muscles': const <Map<String, dynamic>>[],
          'first_workout_date': null,
        });
      case '/api/workouts/start':
        if (options.method == 'POST') {
          workoutStartCallCount++;
          final hold = holdWorkoutStart;
          if (hold != null) await hold.future;
          final body = Map<String, dynamic>.from(options.data as Map? ?? {});
          final routineId = body['routine_id'] as String?;
          final startTime = (serverTodayOverride ?? DateTime.now().toUtc())
              .toUtc()
              .toIso8601String();
          final session = {
            'id': 'ws-new-$workoutStartCallCount',
            'routine_id': routineId,
            'start_time': startTime,
            'status': 'in_progress',
            'local_date': _todayWire(),
            'sets': <Map<String, dynamic>>[],
          };
          user.activeSession = session;
          return _json(session, 201);
        }
        return _json({'detail': 'Method not allowed'}, 405);
      case '/api/workouts/active':
        if (failWorkoutActive) return _json({'detail': 'boom'}, 500);
        return _json({'data': user.activeSession});
      case '/api/workouts/calendar':
        if (failWorkoutCalendar) return _json({'detail': 'boom'}, 500);
        final month = options.queryParameters['month']?.toString();
        if (month != null) workoutCalendarMonthQueries.add(month);
        final dates = <String>{
          ...user.workoutCalendarDates,
          for (final s in user.workoutSessions)
            if (s['status'] == 'completed' && s['local_date'] is String)
              s['local_date'] as String,
        };
        final filtered = [
          for (final d in dates)
            if (month == null || d.startsWith(month)) d,
        ]..sort();
        return _json({'dates': filtered});
      case '/api/workouts/history':
        workoutHistoryCallCount++;
        final month = options.queryParameters['month']?.toString();
        String? start;
        if (month != null) {
          workoutHistoryMonthQueries.add(month);
          final parts = month.split('-');
          final valid =
              parts.length == 2 &&
              int.tryParse(parts[0]) != null &&
              (int.tryParse(parts[1]) ?? 0) >= 1 &&
              (int.tryParse(parts[1]) ?? 0) <= 12;
          if (!valid) return _json({'detail': 'Invalid month format'}, 400);
        } else {
          final days =
              int.tryParse('${options.queryParameters['days'] ?? 30}') ?? 30;
          workoutHistoryDaysQueries.add(days);
          start = _windowStartWire(days);
        }
        final hold = holdWorkoutHistory;
        if (hold != null) await hold.future;
        if (failWorkoutHistory) return _json({'detail': 'boom'}, 500);
        return _json([
          for (final s in user.workoutSessions)
            if ((month == null
                    ? (start == null ||
                          (s['local_date'] is String &&
                              (s['local_date'] as String).compareTo(start) >=
                                  0))
                    : (s['local_date'] is String &&
                          (s['local_date'] as String).startsWith(month))) &&
                (!filterEmptyWorkoutsInHistory ||
                    s['status'] != 'completed' ||
                    ((s['sets'] as List?) ?? const []).any(
                      (st) => st is Map && st['completed'] != false,
                    )))
              {
                'id': s['id'],
                'routine_id': s['routine_id'],
                'routine_name': s['routine_name'],
                'start_time': s['start_time'],
                'end_time': s['end_time'],
                'status': s['status'],
                'local_date': s['local_date'],
                'duration_minutes': s['duration_minutes'],
                'sets': const <Map<String, dynamic>>[],
              },
        ]);
      case '/api/workouts/recovery':
        workoutRecoveryCallCount++;
        if (failWorkoutRecovery) return _json({'detail': 'boom'}, 500);
        return _json({'data': user.recovery});
      case '/api/meals':
        if (options.method == 'POST') return _createMeal(user, options);
        return _getMeals(user, options);
      case '/api/meals/daily':
        return _getMealsDaily(user, options);
      case '/api/meals/recent':
        return _getRecentMeals(user, options);
      case '/api/meals/summary':
        return _getMealSummary(user, options);
      case '/api/meals/estimate':
        return _estimateMeal(options);
      case '/api/cardio/sessions':
        if (options.method == 'POST') {
          return _createCardioSession(user, options);
        }
        return _getCardioSessions(user, options);
      case '/api/cardio/steps':
        if (options.method == 'POST') return _saveSteps(user, options);
        return _getSteps(user, options);
      case '/api/reviews/quota':
        return _getReviewQuota(user);
      case '/api/reviews':
        if (options.method == 'POST') return _createReview(user, options);
        return _getReviews(user, options);
      case '/api/weight/trend':
        return _getWeightTrend(user);
      case '/api/weight/latest':
        return _getWeightLatest(user);
      case '/api/weight':
        if (options.method == 'POST') return _logWeight(user, options);
        return _getWeightHistory(user, options);
    }
    if (path.startsWith('/api/cardio/sessions/')) {
      final id = path.substring('/api/cardio/sessions/'.length);
      if (options.method == 'DELETE') return _deleteCardioSession(user, id);
    }
    if (path.startsWith('/api/meals/')) {
      final id = path.substring('/api/meals/'.length);
      if (options.method == 'PUT') return _updateMeal(user, id, options);
      if (options.method == 'DELETE') return _deleteMeal(user, id);
    }
    if (path.startsWith('/api/routines/')) {
      final id = path.substring('/api/routines/'.length);
      if (options.method == 'DELETE') {
        if (failRoutineDelete) return _json({'detail': 'boom'}, 500);
        if (failRoutineDelete404) {
          return _json({'detail': 'Routine not found'}, 404);
        }
        final idx = user.routines.indexWhere((r) => r['id'] == id);
        if (idx < 0) return _json({'detail': 'Routine not found'}, 404);
        deletedIds.add(id);
        user.routines.removeAt(idx);
        return ResponseBody.fromString('', 204);
      }
      if (options.method == 'PUT') return _saveRoutine(user, options, id: id);
    }
    if (path.startsWith('/api/workouts/') && options.method == 'POST') {
      final rest = path.substring('/api/workouts/'.length);
      final parts = rest.split('/');
      if (parts.length == 2 && parts[1] == 'sets') {
        return _logWorkoutSet(user, parts[0], options);
      }
    }
    if (path.startsWith('/api/workouts/') && options.method == 'PUT') {
      final parts = path.substring('/api/workouts/'.length).split('/');
      if (parts.length == 2 && parts[1] == 'finish') {
        return _finishWorkout(user, parts[0]);
      }
    }
    if (path.startsWith('/api/workouts/') && options.method == 'DELETE') {
      final rest = path.substring('/api/workouts/'.length);
      final parts = rest.split('/');
      if (parts.length == 3 && parts[1] == 'sets') {
        return _deleteWorkoutSet(user, parts[0], parts[2]);
      }
      if (!rest.contains('/')) {
        workoutDeleteCalls.add(rest);
        final hold = holdWorkoutDelete;
        if (hold != null) await hold.future;
        if (failWorkoutDelete) return _json({'detail': 'boom'}, 500);
        for (final s in user.workoutSessions) {
          if (s['id'] == rest) {
            s['status'] = 'cancelled';
            return _json({'status': 'cancelled'});
          }
        }
        return _json({'status': 'cancelled'});
      }
    }
    if (path.startsWith('/api/workouts/') && options.method == 'PATCH') {
      final rest = path.substring('/api/workouts/'.length);
      final parts = rest.split('/');
      if (parts.length == 3 && parts[1] == 'sets') {
        return _patchWorkoutSet(user, parts[0], parts[2], options);
      }
    }
    if (path.startsWith('/api/workouts/') && options.method == 'GET') {
      final id = path.substring('/api/workouts/'.length);
      if (!id.contains('/')) {
        workoutDetailCallCount++;
        final hold = holdWorkoutDetail;
        if (hold != null) await hold.future;
        if (failWorkoutDetailStatus != null) {
          return _json({
            'detail': failWorkoutDetailStatus == 404
                ? 'Workout not found'
                : 'boom',
          }, failWorkoutDetailStatus!);
        }
        if (failWorkoutDetail) return _json({'detail': 'boom'}, 500);
        for (final s in user.workoutSessions) {
          if (s['id'] == id) return _json(Map<String, dynamic>.from(s));
        }
        return _json({'detail': 'Workout not found'}, 404);
      }
    }
    if (path.startsWith('/api/exercises/') && path.endsWith('/history')) {
      final inner = path.substring('/api/exercises/'.length);
      final exId = inner.substring(0, inner.length - '/history'.length);
      final limit =
          int.tryParse('${options.queryParameters['limit'] ?? 20}') ?? 20;
      liftHistoryLimitQueries.add(limit);
      final hold = holdLiftHistory;
      if (hold != null) await hold.future;
      if (failLiftHistory) return _json({'detail': 'boom'}, 500);
      final points = user.exerciseHistory[exId] ?? const [];
      return _json(
        points.length > limit
            ? points.sublist(points.length - limit)
            : List<Map<String, dynamic>>.from(points),
      );
    }
    if (path.endsWith('/previous')) {
      final builder = previousBuilder;
      if (builder != null && path.startsWith('/api/exercises/')) {
        final exId = path.substring(
          '/api/exercises/'.length,
          path.length - '/previous'.length,
        );
        return _json({'data': builder(exId)});
      }
      return _json({'data': null});
    }
    return _json({'detail': 'Not found'}, 404);
  }

  Map<String, dynamic>? _findSession(FakeUser user, String sessionId) {
    if (user.activeSession != null && user.activeSession!['id'] == sessionId) {
      return user.activeSession;
    }
    for (final s in user.workoutSessions) {
      if (s['id'] == sessionId) return s;
    }
    return null;
  }

  Future<ResponseBody> _logWorkoutSet(
    FakeUser user,
    String sessionId,
    RequestOptions options,
  ) async {
    final body = Map<String, dynamic>.from(options.data as Map? ?? {});
    workoutSetLogCalls.add((sessionId: sessionId, body: body));
    final hold = holdWorkoutSetLog;
    if (hold != null) await hold.future;
    if (failWorkoutSetLog) {
      return _json({'detail': 'boom'}, failWorkoutSetLogStatus);
    }
    final session = _findSession(user, sessionId);
    if (session == null) return _json({'detail': 'Workout not found'}, 404);
    final sets = [
      for (final s in (session['sets'] as List? ?? const []))
        Map<String, dynamic>.from(s as Map),
    ];
    final clientId = body['client_id'] as String? ?? '';
    final dropIndex = (body['drop_index'] as num?)?.toInt() ?? 0;

    if (dropIndex > 0) {
      final hasOtherMain = sets.any(
        (s) =>
            s['exercise_id'] == body['exercise_id'] &&
            s['set_number'] == body['set_number'] &&
            ((s['drop_index'] as num?)?.toInt() ?? 0) == 0 &&
            !(clientId.isNotEmpty && s['client_id'] == clientId),
      );
      if (!hasOtherMain) {
        return _json({'detail': 'Log the main set before its drop.'}, 409);
      }
    }

    final existingIdx = sets.indexWhere((s) => s['client_id'] == clientId);
    if (existingIdx >= 0 && clientId.isNotEmpty) {
      final updated = <String, dynamic>{
        ...sets[existingIdx],
        'exercise_id': body['exercise_id'],
        'set_number': body['set_number'],
        'drop_index': dropIndex,
        'reps': body['reps'],
        'weight_kg': (body['weight_kg'] as num).toDouble(),
        'rest_seconds': body['rest_seconds'],
        'completed': body['completed'] ?? true,
      };
      if (body.containsKey('superset_group')) {
        updated['superset_group'] = body['superset_group'];
      } else {
        updated.remove('superset_group');
      }
      sets[existingIdx] = updated;
      session['sets'] = sets;
      return _json(updated, 200);
    }
    final row = <String, dynamic>{
      'id': 'set-fake-${_nextWorkoutSet++}',
      'session_id': sessionId,
      'client_id': clientId,
      'exercise_id': body['exercise_id'],
      'set_number': body['set_number'],
      'drop_index': dropIndex,
      'superset_group': ?body['superset_group'],
      'reps': body['reps'],
      'weight_kg': (body['weight_kg'] as num).toDouble(),
      'rest_seconds': body['rest_seconds'],
      'completed': body['completed'] ?? true,
      'logged_at': DateTime.utc(
        2026,
        12,
        28,
        10,
        0,
        _nextWorkoutSet,
      ).toIso8601String(),
    };
    sets.add(row);
    session['sets'] = sets;
    return _json(row, 201);
  }

  Future<ResponseBody> _deleteWorkoutSet(
    FakeUser user,
    String sessionId,
    String setId,
  ) async {
    workoutSetDeleteCalls.add((sessionId: sessionId, setId: setId));
    final hold = holdWorkoutSetDelete;
    if (hold != null) await hold.future;
    if (failWorkoutSetDelete) return _json({'detail': 'boom'}, 500);
    final session = _findSession(user, sessionId);
    if (session == null) return _json({'detail': 'Workout not found'}, 404);
    final sets = [
      for (final s in (session['sets'] as List? ?? const []))
        Map<String, dynamic>.from(s as Map),
    ];
    final idx = sets.indexWhere((s) => s['id'] == setId);
    if (idx < 0) return _json({'detail': 'Set not found'}, 404);
    final existing = sets[idx];
    final exId = existing['exercise_id'];

    // Match backend grouping & renumbering for the exercise.
    final exRows = [
      for (final s in sets)
        if (s['exercise_id'] == exId) s,
    ];
    exRows.sort((a, b) {
      final bySet = ((a['set_number'] as num?)?.toInt() ?? 0).compareTo(
        (b['set_number'] as num?)?.toInt() ?? 0,
      );
      if (bySet != 0) return bySet;
      final aLa = a['logged_at'] as String?;
      final bLa = b['logged_at'] as String?;
      if (aLa == null && bLa == null) return 0;
      if (aLa == null) return 1;
      if (bLa == null) return -1;
      return DateTime.parse(aLa).compareTo(DateTime.parse(bLa));
    });

    final mains = <Map<String, dynamic>>[];
    final mainsByNum = <int, List<int>>{};
    final dropsByMainPos = <List<Map<String, dynamic>>>[];
    final pendingDrops = <({int idx, Map<String, dynamic> row})>[];

    for (var i = 0; i < exRows.length; i++) {
      final r = exRows[i];
      final dIdx = (r['drop_index'] as num?)?.toInt() ?? 0;
      if (dIdx == 0) {
        final pos = mains.length;
        mains.add(r);
        final setNum = (r['set_number'] as num?)?.toInt() ?? 0;
        mainsByNum.putIfAbsent(setNum, () => []).add(pos);
        dropsByMainPos.add([]);
      } else {
        pendingDrops.add((idx: i, row: r));
      }
    }

    for (final d in pendingDrops) {
      final setNum = (d.row['set_number'] as num?)?.toInt() ?? 0;
      final candidates = mainsByNum[setNum];
      if (candidates == null || candidates.isEmpty) continue;
      if (candidates.length == 1) {
        dropsByMainPos[candidates.first].add(d.row);
        continue;
      }
      final dLa = d.row['logged_at'] as String?;
      final dTs = dLa != null ? DateTime.parse(dLa).toUtc() : null;
      int? chosen;
      if (dTs != null) {
        DateTime? bestTs;
        for (final pos in candidates) {
          final mLa = mains[pos]['logged_at'] as String?;
          if (mLa == null) continue;
          final mTs = DateTime.parse(mLa).toUtc();
          if (mTs.isAfter(dTs)) continue;
          if (bestTs == null || !mTs.isBefore(bestTs)) {
            bestTs = mTs;
            chosen = pos;
          }
        }
      }
      chosen ??= candidates.first;
      dropsByMainPos[chosen].add(d.row);
    }

    for (final drops in dropsByMainPos) {
      drops.sort(
        (a, b) => ((a['drop_index'] as num?)?.toInt() ?? 0).compareTo(
          (b['drop_index'] as num?)?.toInt() ?? 0,
        ),
      );
    }

    final existingDropIdx = (existing['drop_index'] as num?)?.toInt() ?? 0;
    final idsToRemove = <String>{setId};
    final remainingForEx = <Map<String, dynamic>>[];

    if (existingDropIdx > 0) {
      for (var pos = 0; pos < mains.length; pos++) {
        final drops = dropsByMainPos[pos];
        if (drops.any((d) => d['id'] == setId)) {
          final kept = [
            for (final d in drops)
              if (d['id'] != setId) d,
          ];
          for (var i = 0; i < kept.length; i++) {
            kept[i]['drop_index'] = i + 1;
          }
          dropsByMainPos[pos] = kept;
          break;
        }
      }
      for (var pos = 0; pos < mains.length; pos++) {
        remainingForEx.add(mains[pos]);
        remainingForEx.addAll(dropsByMainPos[pos]);
      }
      remainingForEx.sort((a, b) {
        final bySet = ((a['set_number'] as num?)?.toInt() ?? 0).compareTo(
          (b['set_number'] as num?)?.toInt() ?? 0,
        );
        if (bySet != 0) return bySet;
        return ((a['drop_index'] as num?)?.toInt() ?? 0).compareTo(
          (b['drop_index'] as num?)?.toInt() ?? 0,
        );
      });
    } else {
      final ownerPos = mains.indexWhere((m) => m['id'] == setId);
      if (ownerPos >= 0) {
        for (final d in dropsByMainPos[ownerPos]) {
          idsToRemove.add(d['id'] as String);
        }
      }
      var newNumber = 0;
      for (var pos = 0; pos < mains.length; pos++) {
        if (pos == ownerPos) continue;
        newNumber++;
        mains[pos]['set_number'] = newNumber;
        remainingForEx.add(mains[pos]);
        for (final d in dropsByMainPos[pos]) {
          d['set_number'] = newNumber;
          remainingForEx.add(d);
        }
      }
    }

    sets.removeWhere((s) => idsToRemove.contains(s['id']));
    session['sets'] = sets;
    return _json(remainingForEx);
  }

  /// Like the server: only main sets are counted.
  ResponseBody _finishWorkout(FakeUser user, String sessionId) {
    workoutFinishCalls.add(sessionId);
    final session = _findSession(user, sessionId);
    if (session == null) return _json({'detail': 'Workout not found'}, 404);
    session['status'] = 'completed';
    if (user.activeSession?['id'] == sessionId) user.activeSession = null;
    final mains = [
      for (final s in (session['sets'] as List? ?? const []))
        if (((s as Map)['drop_index'] as num? ?? 0) == 0) s,
    ];
    return _json({
      'session': session,
      'sets_logged': finishSetsLogged ?? mains.length,
      'duration_minutes': 60,
      'muscle_groups': const ['chest'],
    });
  }

  Future<ResponseBody> _patchWorkoutSet(
    FakeUser user,
    String sessionId,
    String setId,
    RequestOptions options,
  ) async {
    final body = Map<String, dynamic>.from(options.data as Map? ?? {});
    workoutSetUpdateCalls.add((sessionId: sessionId, setId: setId, body: body));
    final hold = holdWorkoutSetUpdate;
    if (hold != null) await hold.future;
    if (failWorkoutSetUpdate) {
      return _json({
        'detail': failWorkoutSetUpdateStatus == 404 ? 'Set not found' : 'boom',
      }, failWorkoutSetUpdateStatus);
    }
    final session = _findSession(user, sessionId);
    if (session == null) return _json({'detail': 'Workout not found'}, 404);
    final sets = [
      for (final s in (session['sets'] as List? ?? const []))
        Map<String, dynamic>.from(s as Map),
    ];
    final setIdx = sets.indexWhere((s) => s['id'] == setId);
    if (setIdx < 0) return _json({'detail': 'Set not found'}, 404);
    final updated = Map<String, dynamic>.from(sets[setIdx]);
    if (body.containsKey('weight_kg')) {
      updated['weight_kg'] = (body['weight_kg'] as num).toDouble();
    }
    if (body.containsKey('reps')) {
      updated['reps'] = (body['reps'] as num).toInt();
    }
    sets[setIdx] = updated;
    session['sets'] = sets;
    return _json(updated);
  }

  Future<ResponseBody> _getProfile(FakeUser user) async {
    final hold = holdProfileGet;
    if (hold != null) await hold.future;
    if (failProfileGet) return _json({'detail': 'boom'}, 500);
    return _json(Map<String, dynamic>.from(user.profile));
  }

  Future<ResponseBody> _updateProfile(
    FakeUser user,
    RequestOptions options,
  ) async {
    final body = Map<String, dynamic>.from(options.data as Map);
    profileUpdateBodies.add(body);
    final hold = holdProfileUpdate;
    if (hold != null) await hold.future;
    if (failProfileUpdate) {
      return _json({
        'detail': failProfileUpdateDetail,
      }, failProfileUpdateStatus);
    }
    for (final entry in body.entries) {
      user.profile[entry.key] = entry.value;
    }
    if (body.containsKey('goal') && body['goal'] == null) {
      for (final key in const [
        'maintenance_calories',
        'daily_calorie_target',
        'daily_protein_target_g',
        'daily_carbs_target_g',
        'daily_fat_target_g',
      ]) {
        user.profile[key] = null;
      }
    }
    return _json(Map<String, dynamic>.from(user.profile));
  }

  Future<ResponseBody> _calculatePlan(FakeUser user) async {
    calculatePlanCallCount++;
    final hold = holdCalculatePlan;
    if (hold != null) await hold.future;
    if (failCalculatePlanStatus != null) {
      return _json({
        'detail': failCalculatePlanDetail ?? 'Plan error',
      }, failCalculatePlanStatus!);
    }
    const required = [
      ('gender', 'gender'),
      ('age', 'age'),
      ('height_cm', 'height'),
      ('weight_kg', 'weight'),
      ('activity_level', 'activity level'),
      ('goal', 'goal'),
    ];
    final missing = [
      for (final item in required)
        if (user.profile[item.$1] == null) item.$2,
    ];
    if (missing.isNotEmpty) {
      final joined = missing.length == 1
          ? missing.first
          : missing.length == 2
          ? '${missing[0]} and ${missing[1]}'
          : '${missing.sublist(0, missing.length - 1).join(', ')} and ${missing.last}';
      return _json({
        'detail': 'Add your $joined to work out your daily targets.',
      }, 400);
    }

    final weightKg = (user.profile['weight_kg'] as num).toDouble();
    final goal = user.profile['goal'] as String;
    final gender = user.profile['gender'] as String;
    final floor = gender == 'female' ? 1200 : 1500;
    const maintenance = 2310;
    final targetCals = calculatePlanFloorApplied
        ? floor
        : goal == 'hypertrophy'
        ? maintenance + 300
        : goal == 'maintenance'
        ? maintenance
        : maintenance - 500;
    final protein = (weightKg * 2.0).toInt();
    final fatCals = (targetCals * 0.25).toInt();
    final fat = fatCals ~/ 9;
    final carbs = ((targetCals - protein * 4 - fatCals) ~/ 4).clamp(0, 9999);

    user.profile['maintenance_calories'] = maintenance;
    user.profile['daily_calorie_target'] = targetCals;
    user.profile['daily_protein_target_g'] = protein;
    user.profile['daily_carbs_target_g'] = carbs;
    user.profile['daily_fat_target_g'] = fat;

    return _json({...user.profile, 'floor_applied': calculatePlanFloorApplied});
  }

  static String _exerciseNameKey(String name) =>
      name.trim().split(RegExp(r'\s+')).join(' ').toLowerCase();

  ResponseBody _createExercise(RequestOptions options) {
    final body = Map<String, dynamic>.from(options.data as Map);
    exerciseCreateBodies.add(body);
    final name = (body['name'] as String).trim();
    final key = _exerciseNameKey(name);
    for (final existing in exercises) {
      if (_exerciseNameKey(existing['name'] as String) == key) {
        return _json(Map<String, dynamic>.from(existing), 200);
      }
    }
    final created = <String, dynamic>{
      'id': 'ex-custom-${_nextExercise++}',
      'name': name,
      'muscle_group': body['muscle_group'],
    };
    exercises.add(created);
    return _json(created, 201);
  }

  Map<String, dynamic> _catalogue(String exerciseId) {
    final found = exercises.where((c) => c['id'] == exerciseId);
    final c = found.isEmpty
        ? {'name': 'Exercise', 'muscle_group': 'chest'}
        : found.first;
    return {'name': c['name'], 'muscle_group': c['muscle_group']};
  }

  Future<ResponseBody> _saveRoutine(
    FakeUser user,
    RequestOptions options, {
    String? id,
  }) async {
    final body = Map<String, dynamic>.from(options.data as Map);
    if (failRoutineSaveWith422) {
      return _json({
        'detail': [
          {
            'type': 'less_than_equal',
            'loc': ['body', 'exercises', 0, 'target_sets'],
            'msg': 'Input should be less than or equal to 20',
          },
        ],
      }, 422);
    }
    if (id == null) {
      createBodies.add(body);
      final hold = holdCreate;
      if (hold != null) await hold.future;
    } else {
      updateBodies.add(body);
    }
    final routineId = id ?? 'r-new-${_nextRoutine++}';
    final routine = {
      'id': routineId,
      'name': body['name'],
      'notes': body['notes'],
      'exercises': [
        for (final e in (body['exercises'] as List? ?? const []))
          {
            ..._catalogue((e as Map)['exercise_id'] as String),
            'id': 're-$routineId-${e['sort_order']}',
            ...Map<String, dynamic>.from(e),
          },
      ],
    };
    if (id == null) {
      user.routines.add(routine);
    } else {
      final i = user.routines.indexWhere((r) => r['id'] == id);
      if (i >= 0) user.routines[i] = routine;
    }
    return _json(routine, id == null ? 201 : 200);
  }

  static double _round1(num v) => double.parse(v.toDouble().toStringAsFixed(1));
  static double _round2(num v) => double.parse(v.toDouble().toStringAsFixed(2));

  String _todayWire() {
    final now = serverTodayOverride ?? DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<ResponseBody> _createMeal(
    FakeUser user,
    RequestOptions options,
  ) async {
    final body = Map<String, dynamic>.from(options.data as Map);
    mealCreateBodies.add(body);
    final hold = holdMealCreate;
    if (hold != null) await hold.future;
    if (failMealsSave) return _json({'detail': 'boom'}, 500);

    final id = body['id'] as String? ?? 'm-new-${_nextMeal++}';
    for (final u in usersByEmail.values) {
      final match = u.meals.where((m) => m['id'] == id);
      if (match.isNotEmpty) {
        if (u != user) {
          return _json({'detail': 'A meal with this id already exists.'}, 409);
        }
        return _json(match.first, 200);
      }
    }

    final tick = ++_mealClockTick;
    final stamp = DateTime.utc(2026, 12, 14, 12, 0, tick).toIso8601String();
    final row = <String, dynamic>{
      'id': id,
      'user_id': user.email,
      'name': (body['name'] as String).trim(),
      'calories': (body['calories'] as num).toInt(),
      'protein_g': _round1(body['protein_g'] as num),
      'carbs_g': _round1(body['carbs_g'] as num),
      'fat_g': _round1(body['fat_g'] as num),
      'fiber_g': body['fiber_g'] == null
          ? null
          : _round1(body['fiber_g'] as num),
      'meal_type': body['meal_type'],
      'date': body['date'],
      'source': body['source'] ?? 'manual',
      'logged_at': body['logged_at'] ?? stamp,
      'created_at': stamp,
      'updated_at': stamp,
    };
    user.meals.add(row);

    if (dropNextMealCreateResponse) {
      dropNextMealCreateResponse = false;
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.receiveTimeout,
        message: 'Simulated lost response',
      );
    }

    return _json(row, 201);
  }

  Future<ResponseBody> _getMeals(FakeUser user, RequestOptions options) async {
    final date = (options.queryParameters['date'] ?? _todayWire()).toString();
    mealsGetDates.add(date);
    final hold = holdMealsByDate[date];
    if (hold != null) await hold.future;
    if (failMealsGet) return _json({'detail': 'boom'}, 500);

    final rows = user.meals.where((m) => m['date'] == date).toList()
      ..sort((a, b) {
        final la = (a['logged_at'] ?? a['created_at'] ?? '') as String;
        final lb = (b['logged_at'] ?? b['created_at'] ?? '') as String;
        final cmp = la.compareTo(lb);
        if (cmp != 0) return cmp;
        return ((a['created_at'] ?? '') as String).compareTo(
          (b['created_at'] ?? '') as String,
        );
      });
    return _json(rows);
  }

  Future<ResponseBody> _getRecentMeals(
    FakeUser user,
    RequestOptions options,
  ) async {
    if (failRecentMeals) return _json({'detail': 'boom'}, 500);
    final limit =
        int.tryParse((options.queryParameters['limit'] ?? '8').toString()) ?? 8;
    final sorted = List<Map<String, dynamic>>.from(user.meals)
      ..sort((a, b) {
        final la = (a['logged_at'] ?? a['created_at'] ?? '') as String;
        final lb = (b['logged_at'] ?? b['created_at'] ?? '') as String;
        final cmp = lb.compareTo(la);
        if (cmp != 0) return cmp;
        return ((b['created_at'] ?? '') as String).compareTo(
          (a['created_at'] ?? '') as String,
        );
      });
    final seen = <String>{};
    final recent = <Map<String, dynamic>>[];
    for (final row in sorted) {
      final key = (row['name'] as String? ?? '')
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), ' ');
      if (seen.add(key)) {
        recent.add(row);
        if (recent.length == limit) break;
      }
    }
    return _json(recent);
  }

  Future<ResponseBody> _getMealSummary(
    FakeUser user,
    RequestOptions options,
  ) async {
    final date = (options.queryParameters['date'] ?? _todayWire()).toString();
    mealSummaryDates.add(date);
    final hold = holdMealsByDate[date];
    if (hold != null) await hold.future;
    if (failMealsGet) return _json({'detail': 'boom'}, 500);

    final dayMeals = user.meals.where((m) => m['date'] == date);
    var calories = 0;
    var protein = 0.0;
    var carbs = 0.0;
    var fat = 0.0;
    var fiber = 0.0;
    var mealCount = 0;
    var fiberMealCount = 0;
    for (final m in dayMeals) {
      mealCount++;
      calories += (m['calories'] as num?)?.toInt() ?? 0;
      protein += (m['protein_g'] as num?)?.toDouble() ?? 0.0;
      carbs += (m['carbs_g'] as num?)?.toDouble() ?? 0.0;
      fat += (m['fat_g'] as num?)?.toDouble() ?? 0.0;
      if (m['fiber_g'] != null) {
        fiberMealCount++;
        fiber += (m['fiber_g'] as num).toDouble();
      }
    }
    final effectiveTargets =
        user.targets ??
        (user.profile['daily_calorie_target'] != null
            ? {
                'daily_calorie_target': user.profile['daily_calorie_target'],
                'daily_protein_target_g':
                    user.profile['daily_protein_target_g'],
                'daily_carbs_target_g': user.profile['daily_carbs_target_g'],
                'daily_fat_target_g': user.profile['daily_fat_target_g'],
              }
            : null);
    final cardioAdds = user.profile['cardio_adds_to_budget'] == true;
    var cardioKcal = 0;
    for (final s in user.cardioSessions) {
      if (s['date'] == date && s['calories_burned'] != null) {
        cardioKcal += (s['calories_burned'] as num).toInt();
      }
    }
    return _json({
      'date': date,
      'targets': effectiveTargets,
      'consumed': {
        'calories': calories,
        'protein_g': _round1(protein),
        'carbs_g': _round1(carbs),
        'fat_g': _round1(fat),
        'fiber_g': _round1(fiber),
        'meal_count': mealCount,
        'fiber_meal_count': fiberMealCount,
      },
      'cardio_adds_to_budget': cardioAdds,
      'cardio_kcal': cardioKcal,
    });
  }

  Future<ResponseBody> _getMealsDaily(
    FakeUser user,
    RequestOptions options,
  ) async {
    final days =
        int.tryParse((options.queryParameters['days'] ?? '30').toString()) ??
        30;
    dailyMealsDaysQueries.add(days);
    final hold = holdDailyMeals;
    if (hold != null) await hold.future;
    if (failDailyMeals) return _json({'detail': 'boom'}, 500);
    if (days < 1 || days > 400) {
      return _json({'detail': 'days must be between 1 and 400'}, 422);
    }

    final now = serverTodayOverride ?? DateTime.now();
    final startDate = DateTime(now.year, now.month, now.day - (days - 1));
    final byDay = <String, List<Map<String, dynamic>>>{};
    for (final m in user.meals) {
      final dateStr = m['date']?.toString();
      if (dateStr == null) continue;
      final parts = dateStr.split('-');
      if (parts.length != 3) continue;
      final d = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      if (d.isBefore(startDate)) continue;
      byDay.putIfAbsent(dateStr, () => []).add(m);
    }

    final sortedDates = byDay.keys.toList()..sort();
    final result = <Map<String, dynamic>>[];
    for (final dateStr in sortedDates) {
      final dayMeals = byDay[dateStr]!;
      var calories = 0;
      var protein = 0.0;
      var carbs = 0.0;
      var fat = 0.0;
      var fiber = 0.0;
      var fiberMealCount = 0;
      for (final m in dayMeals) {
        calories += (m['calories'] as num?)?.toInt() ?? 0;
        protein += (m['protein_g'] as num?)?.toDouble() ?? 0.0;
        carbs += (m['carbs_g'] as num?)?.toDouble() ?? 0.0;
        fat += (m['fat_g'] as num?)?.toDouble() ?? 0.0;
        if (m['fiber_g'] != null) {
          fiberMealCount++;
          fiber += (m['fiber_g'] as num).toDouble();
        }
      }
      result.add({
        'date': dateStr,
        'calories': calories,
        'protein_g': _round1(protein),
        'carbs_g': _round1(carbs),
        'fat_g': _round1(fat),
        'fiber_g': fiberMealCount > 0 ? _round1(fiber) : null,
        'meal_count': dayMeals.length,
        'fiber_meal_count': fiberMealCount,
      });
    }
    return _json(result);
  }

  Future<ResponseBody> _updateMeal(
    FakeUser user,
    String id,
    RequestOptions options,
  ) async {
    final body = Map<String, dynamic>.from(options.data as Map);
    mealUpdateBodies.add(body);
    if (failMealsSave) return _json({'detail': 'boom'}, 500);

    final idx = user.meals.indexWhere((m) => m['id'] == id);
    if (idx < 0) return _json({'detail': 'Meal not found'}, 404);

    final row = Map<String, dynamic>.from(user.meals[idx]);
    if (body.containsKey('name')) {
      row['name'] = (body['name'] as String).trim();
    }
    if (body.containsKey('calories')) {
      row['calories'] = (body['calories'] as num).toInt();
    }
    for (final k in const ['protein_g', 'carbs_g', 'fat_g', 'fiber_g']) {
      if (body.containsKey(k)) {
        final val = body[k];
        row[k] = val == null ? null : _round1(val as num);
      }
    }
    if (body.containsKey('meal_type')) {
      row['meal_type'] = body['meal_type'];
    }
    if (body.containsKey('date')) {
      row['date'] = body['date'];
    }
    row['updated_at'] = DateTime.utc(
      2026,
      12,
      14,
      12,
      1,
      ++_mealClockTick,
    ).toIso8601String();
    user.meals[idx] = row;
    return _json(row);
  }

  Future<ResponseBody> _deleteMeal(FakeUser user, String id) async {
    if (failMealDelete) return _json({'detail': 'boom'}, 500);
    final idx = user.meals.indexWhere((m) => m['id'] == id);
    if (idx < 0) return _json({'detail': 'Meal not found'}, 404);
    user.meals.removeAt(idx);
    return _json({'message': 'Meal successfully deleted'});
  }

  Future<ResponseBody> _estimateMeal(RequestOptions options) async {
    final body = Map<String, dynamic>.from(options.data as Map);
    mealEstimateBodies.add(body);
    if (failMealEstimate401Once) {
      failMealEstimate401Once = false;
      return _json({'detail': 'Expired token'}, 401);
    }
    final hold = holdMealEstimate;
    if (hold != null) await hold.future;
    if (failMealEstimateOffline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        message: 'Simulated offline',
      );
    }
    if (failMealEstimateTimeout) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.receiveTimeout,
        message: 'Simulated timeout',
      );
    }
    if (mealEstimateStatus != 200) {
      return _json({
        'detail': mealEstimateErrorDetail ?? 'Estimate error',
      }, mealEstimateStatus);
    }
    final hasImage = body['image_base64'] != null;
    return _json(
      mealEstimateResponse ??
          {
            'dishes': [
              {
                'name': 'Grilled chicken',
                'calories': 320,
                'protein_g': 45.0,
                'carbs_g': 0.0,
                'fat_g': 14.0,
              },
              {
                'name': 'Brown rice',
                'calories': 215,
                'protein_g': 5.0,
                'carbs_g': 45.0,
                'fat_g': 2.0,
              },
            ],
            'total': {
              'calories': 535,
              'protein_g': 50.0,
              'carbs_g': 45.0,
              'fat_g': 16.0,
            },
            'confidence': 'medium',
            'source': hasImage ? 'photo' : 'text',
          },
    );
  }

  @override
  void close({bool force = false}) {}

  String _windowStartWire(int days) {
    final now = serverTodayOverride ?? DateTime.now();
    final start = DateTime(now.year, now.month, now.day - (days - 1));
    final y = start.year.toString().padLeft(4, '0');
    final m = start.month.toString().padLeft(2, '0');
    final d = start.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<ResponseBody> _createCardioSession(
    FakeUser user,
    RequestOptions options,
  ) async {
    final body = Map<String, dynamic>.from(options.data as Map);
    cardioCreateBodies.add(body);
    final hold = holdCardioCreate;
    if (hold != null) await hold.future;
    if (failCardioSave) return _json({'detail': 'boom'}, 500);

    final id = body['id'] as String? ?? 'cs-new-${_nextCardio++}';
    for (final u in usersByEmail.values) {
      final match = u.cardioSessions.where((s) => s['id'] == id);
      if (match.isNotEmpty) {
        if (u != user) {
          return _json({
            'detail': 'A cardio session with this id already exists.',
          }, 409);
        }
        return _json(match.first, 200);
      }
    }

    final tick = ++_cardioClockTick;
    final stamp = DateTime.utc(2026, 12, 14, 12, 0, tick).toIso8601String();
    final row = <String, dynamic>{
      'id': id,
      'user_id': user.email,
      'activity_type': body['activity_type'],
      'intensity': body['intensity'],
      'duration_minutes': (body['duration_minutes'] as num).toInt(),
      'calories_burned': body['calories_burned'] == null
          ? null
          : (body['calories_burned'] as num).toInt(),
      'distance_km': body['distance_km'] == null
          ? null
          : _round2(body['distance_km'] as num),
      'date': body['date'],
      'created_at': stamp,
      'updated_at': stamp,
    };
    user.cardioSessions.add(row);

    if (dropNextCardioCreateResponse) {
      dropNextCardioCreateResponse = false;
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.receiveTimeout,
        message: 'Simulated lost response',
      );
    }

    return _json(row, 201);
  }

  Future<ResponseBody> _getCardioSessions(
    FakeUser user,
    RequestOptions options,
  ) async {
    final days =
        int.tryParse((options.queryParameters['days'] ?? '7').toString()) ?? 7;
    cardioSessionsDaysQueries.add(days);
    final hold = holdCardioSessionsGet;
    if (hold != null) await hold.future;
    if (failCardioSessionsGet) return _json({'detail': 'boom'}, 500);

    final start = _windowStartWire(days);
    final rows =
        user.cardioSessions
            .where((s) => (s['date'] as String).compareTo(start) >= 0)
            .toList()
          ..sort((a, b) {
            final cmp = (b['date'] as String).compareTo(a['date'] as String);
            if (cmp != 0) return cmp;
            return ((b['created_at'] ?? '') as String).compareTo(
              (a['created_at'] ?? '') as String,
            );
          });
    return _json(rows);
  }

  Future<ResponseBody> _deleteCardioSession(FakeUser user, String id) async {
    cardioDeletedIds.add(id);
    if (failCardioDelete) return _json({'detail': 'boom'}, 500);
    final idx = user.cardioSessions.indexWhere((s) => s['id'] == id);
    if (idx < 0) return _json({'detail': 'Cardio session not found'}, 404);
    user.cardioSessions.removeAt(idx);
    return _json({'message': 'Cardio session deleted'});
  }

  Future<ResponseBody> _saveSteps(FakeUser user, RequestOptions options) async {
    final body = Map<String, dynamic>.from(options.data as Map);
    stepsSaveBodies.add(body);
    final hold = holdStepsSave;
    if (hold != null) await hold.future;
    if (failStepsSave) return _json({'detail': 'boom'}, 500);

    final date = body['date'] as String;
    final stepCount = (body['step_count'] as num).toInt();
    final tick = ++_cardioClockTick;
    final stamp = DateTime.utc(2026, 12, 14, 12, 0, tick).toIso8601String();
    final existingIdx = user.steps.indexWhere((s) => s['date'] == date);
    if (existingIdx >= 0) {
      final updated = Map<String, dynamic>.from(user.steps[existingIdx]);
      updated['step_count'] = stepCount;
      updated['updated_at'] = stamp;
      user.steps[existingIdx] = updated;
      return _json(updated, 200);
    }
    final row = <String, dynamic>{
      'id': 'st-new-${_nextSteps++}',
      'user_id': user.email,
      'step_count': stepCount,
      'date': date,
      'created_at': stamp,
      'updated_at': stamp,
    };
    user.steps.add(row);
    return _json(row, 200);
  }

  Future<ResponseBody> _getSteps(FakeUser user, RequestOptions options) async {
    final days =
        int.tryParse((options.queryParameters['days'] ?? '7').toString()) ?? 7;
    cardioStepsDaysQueries.add(days);
    final hold = holdStepsGet;
    if (hold != null) await hold.future;
    if (failStepsGet) return _json({'detail': 'boom'}, 500);

    final start = _windowStartWire(days);
    final rows =
        user.steps
            .where((s) => (s['date'] as String).compareTo(start) >= 0)
            .toList()
          ..sort(
            (a, b) => (b['date'] as String).compareTo(a['date'] as String),
          );
    return _json(rows);
  }

  Future<ResponseBody> _getReviewQuota(FakeUser user) async {
    reviewQuotaCallCount++;
    final hold = holdReviewQuota;
    if (hold != null) await hold.future;
    if (failReviewQuota) return _json({'detail': 'boom'}, 500);
    return _json({
      'daily_limit': reviewDailyLimit,
      'remaining': user.reviewQuotaRemaining ?? reviewDailyLimit,
    });
  }

  Future<ResponseBody> _getReviews(
    FakeUser user,
    RequestOptions options,
  ) async {
    final days =
        int.tryParse((options.queryParameters['days'] ?? '7').toString()) ?? 7;
    reviewsDaysQueries.add(days);
    final start = _windowStartWire(days);
    final rows =
        user.reviews
            .where((r) => (r['date'] as String).compareTo(start) >= 0)
            .map((r) => Map<String, dynamic>.from(r))
            .toList()
          ..sort((a, b) {
            final cmp = (b['date'] as String).compareTo(a['date'] as String);
            if (cmp != 0) return cmp;
            return ((b['updated_at'] ?? '') as String).compareTo(
              (a['updated_at'] ?? '') as String,
            );
          });
    final hold = holdReviewsGet;
    if (hold != null) await hold.future;
    if (failReviewsGet) return _json({'detail': 'boom'}, 500);
    return _json(rows);
  }

  Future<ResponseBody> _createReview(
    FakeUser user,
    RequestOptions options,
  ) async {
    final body = Map<String, dynamic>.from(options.data as Map);
    reviewCreateBodies.add(body);
    final type = body['review_type'] as String;
    final date = body['date'] as String;
    final redo = body['redo'] as bool? ?? false;

    final hold = holdReviewCreate;
    if (hold != null) await hold.future;
    if (failReviewCreateOffline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        message: 'Simulated offline',
      );
    }
    if (failReviewCreateTimeout) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.receiveTimeout,
        message: 'Simulated timeout',
      );
    }

    final existingIdx = user.reviews.indexWhere(
      (r) => r['review_type'] == type && r['date'] == date,
    );
    if (existingIdx >= 0 && !redo) {
      return _json(user.reviews[existingIdx], 200);
    }
    if (reviewCreateStatus != null) {
      return _json({
        'detail': reviewCreateErrorDetail ?? 'Review error',
      }, reviewCreateStatus!);
    }

    final baseDay = serverTodayOverride ?? DateTime.utc(2026, 12, 14);
    final tick = ++_reviewClockTick;
    final stamp = DateTime.utc(
      baseDay.year,
      baseDay.month,
      baseDay.day,
      12,
      0,
      tick,
    ).toIso8601String();

    final text =
        reviewTextBuilder?.call(type, date, redo) ??
        'You logged solid work on $date.\n\n'
            'What went well\n'
            '• You stayed consistent with your plan.\n\n'
            'Try next\n'
            '• Keep logging every session.';

    if (existingIdx >= 0) {
      final updated = Map<String, dynamic>.from(user.reviews[existingIdx]);
      updated['review_text'] = text;
      updated['updated_at'] = stamp;
      user.reviews[existingIdx] = updated;
      _decrementReviewQuota(user);
      return _json(updated, 200);
    }

    final row = <String, dynamic>{
      'id': 'rev-${_nextReview++}',
      'review_type': type,
      'date': date,
      'review_text': text,
      'created_at': stamp,
      'updated_at': stamp,
    };
    user.reviews.add(row);
    _decrementReviewQuota(user);
    return _json(row, 201);
  }

  void _decrementReviewQuota(FakeUser user) {
    final remaining = user.reviewQuotaRemaining ?? reviewDailyLimit;
    if (remaining > 0) {
      user.reviewQuotaRemaining = remaining - 1;
    }
  }

  Future<ResponseBody> _getWeightTrend(FakeUser user) async {
    weightTrendCallCount++;
    final hold = holdWeightTrend;
    if (hold != null) await hold.future;
    if (failWeightTrend) return _json({'detail': 'boom'}, 500);
    if (user.weightTrendOverride != null) {
      return _json(Map<String, dynamic>.from(user.weightTrendOverride!));
    }

    final sorted =
        user.weightLogs.map((r) => Map<String, dynamic>.from(r)).toList()..sort(
          (a, b) => (a['date'] as String).compareTo(b['date'] as String),
        );
    if (sorted.isEmpty) {
      return _json({
        'points': const <Map<String, dynamic>>[],
        'trend_kg': null,
        'latest_weight_kg': null,
        'latest_date': null,
        'stale': false,
        'average_7d_kg': null,
        'weekly_rate_kg': null,
        'changes': const <Map<String, dynamic>>[],
        'target_weight_kg': user.profile['target_weight_kg'],
        'to_target_kg': null,
        'target_reached': false,
        'pace': null,
        'projection': {
          'date': null,
          'reason': 'need_weigh_ins',
          'weigh_ins_needed': 3,
          'days_needed': 0,
        },
      });
    }

    final points = [
      for (final r in sorted)
        {
          'date': r['date'],
          'weight_kg': (r['weight_kg'] as num).toDouble(),
          'trend_kg': (r['weight_kg'] as num).toDouble(),
        },
    ];
    final latest = sorted.last;
    final latestWeight = (latest['weight_kg'] as num).toDouble();
    final trendRounded = double.parse(latestWeight.toStringAsFixed(1));
    final targetRaw = user.profile['target_weight_kg'];
    final target = targetRaw is num ? targetRaw.toDouble() : null;
    final toTarget = target == null
        ? null
        : (trendRounded - target).abs() < 0.001
        ? 0.0
        : double.parse((trendRounded - target).abs().toStringAsFixed(1));

    return _json({
      'points': points,
      'trend_kg': trendRounded,
      'latest_weight_kg': latestWeight,
      'latest_date': latest['date'],
      'stale': false,
      'average_7d_kg': trendRounded,
      'weekly_rate_kg': null,
      'changes': const <Map<String, dynamic>>[],
      'target_weight_kg': target,
      'to_target_kg': toTarget,
      'target_reached': target != null && trendRounded <= target,
      'pace': null,
      'projection': {
        'date': null,
        'reason': target == null
            ? 'no_target'
            : (trendRounded <= target ? 'reached' : 'need_weigh_ins'),
        'weigh_ins_needed': sorted.length >= 3 ? 0 : 3 - sorted.length,
        'days_needed': 0,
      },
    });
  }

  Future<ResponseBody> _getWeightLatest(FakeUser user) async {
    weightLatestCallCount++;
    if (failWeightLatest) return _json({'detail': 'boom'}, 500);
    if (user.weightLogs.isEmpty) {
      return _json({'detail': 'No weight log found'}, 404);
    }
    final sorted =
        user.weightLogs.map((r) => Map<String, dynamic>.from(r)).toList()..sort(
          (a, b) => (b['date'] as String).compareTo(a['date'] as String),
        );
    return _json(sorted.first);
  }

  Future<ResponseBody> _getWeightHistory(
    FakeUser user,
    RequestOptions options,
  ) async {
    weightHistoryCallCount++;
    final days =
        int.tryParse((options.queryParameters['days'] ?? '30').toString()) ??
        30;
    weightHistoryDaysQueries.add(days);
    final hold = holdWeightHistory;
    if (hold != null) await hold.future;
    if (failWeightHistory) return _json({'detail': 'boom'}, 500);
    final start = _windowStartWire(days);
    final sorted =
        user.weightLogs
            .where((r) => (r['date'] as String).compareTo(start) >= 0)
            .map((r) => Map<String, dynamic>.from(r))
            .toList()
          ..sort(
            (a, b) => (b['date'] as String).compareTo(a['date'] as String),
          );
    return _json(sorted);
  }

  Future<ResponseBody> _logWeight(FakeUser user, RequestOptions options) async {
    final body = Map<String, dynamic>.from(options.data as Map);
    weightLogBodies.add(body);
    final hold = holdWeightLog;
    if (hold != null) await hold.future;
    if (failWeightLog) return _json({'detail': 'boom'}, 500);

    final date = body['date'] as String;
    final weightKg = (body['weight_kg'] as num).toDouble();
    final tick = ++_weightClockTick;
    final stamp = DateTime(2026, 12, 22, 8, 0, tick).toIso8601String();
    final existingIdx = user.weightLogs.indexWhere((r) => r['date'] == date);
    if (existingIdx >= 0) {
      final updated = Map<String, dynamic>.from(user.weightLogs[existingIdx]);
      updated['weight_kg'] = weightKg;
      updated['updated_at'] = stamp;
      user.weightLogs[existingIdx] = updated;
      // Clear override so the next trend reflects the newly saved weigh-in.
      user.weightTrendOverride = null;
      return _json(updated, 200);
    }
    final row = <String, dynamic>{
      'id': 'w-new-${_nextWeight++}',
      'user_id': user.email,
      'weight_kg': weightKg,
      'date': date,
      'created_at': stamp,
      'updated_at': stamp,
    };
    user.weightLogs.add(row);
    user.weightTrendOverride = null;
    return _json(row, 200);
  }
}
