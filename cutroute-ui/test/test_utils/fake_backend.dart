import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// One fake person on the fake server: their own routines and open workout.
class FakeUser {
  final String email;
  final String accessToken;
  final List<Map<String, dynamic>> routines;
  Map<String, dynamic>? activeSession;

  /// What `/api/workouts/recovery` returns for this person (empty = the
  /// backend's "all 16 groups, never trained" answer is not simulated).
  final List<Map<String, dynamic>> recovery;

  FakeUser({
    required this.email,
    required this.accessToken,
    List<Map<String, dynamic>>? routines,
    List<Map<String, dynamic>>? recovery,
    this.activeSession,
  }) : routines = routines ?? [],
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

  int _nextRoutine = 1;

  /// `hang`: the sign-out request never answers (until it is cancelled).
  /// `fail`: it answers 500.
  bool hangSignOut = false;
  bool failSignOut = false;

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
    if (path == '/api/auth/signin') {
      final data = options.data as Map;
      final user = usersByEmail[data['email']];
      if (user == null) return _json({'detail': 'Invalid'}, 401);
      return _json({
        'access_token': user.accessToken,
        'refresh_token': 'refresh-${user.accessToken}',
      });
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
        return _json({'email': user.email, 'onboarding_completed': true});
      case '/api/routines':
        if (options.method == 'POST') return _saveRoutine(user, options);
        return _json({'data': user.routines});
      case '/api/exercises':
        final q = (options.queryParameters['q'] ?? '').toString().toLowerCase();
        return _json({
          'data': [
            for (final e in exercises)
              if ((e['name'] as String).toLowerCase().contains(q)) e,
          ],
        });
      case '/api/workouts/active':
        return _json({'data': user.activeSession});
      case '/api/workouts/calendar':
        return _json({'dates': <String>[]});
      case '/api/workouts/recovery':
        return _json({'data': user.recovery});
    }
    if (path.startsWith('/api/routines/')) {
      final id = path.substring('/api/routines/'.length);
      if (options.method == 'DELETE') {
        if (failRoutineDelete) return _json({'detail': 'boom'}, 500);
        deletedIds.add(id);
        user.routines.removeWhere((r) => r['id'] == id);
        return ResponseBody.fromString('', 204);
      }
      if (options.method == 'PUT') return _saveRoutine(user, options, id: id);
    }
    if (path.endsWith('/previous')) return _json({'data': null});
    return _json({'detail': 'Not found'}, 404);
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

  @override
  void close({bool force = false}) {}
}
