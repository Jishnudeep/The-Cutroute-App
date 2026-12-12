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

  FakeUser({
    required this.email,
    required this.accessToken,
    this.routines = const [],
    this.activeSession,
  });
}

/// A stand-in for the backend that answers by whoever the bearer token
/// belongs to, so tests can sign in as two different people. Never touches a
/// real network.
class FakeBackend implements HttpClientAdapter {
  final Map<String, FakeUser> usersByEmail;

  /// Every `Authorization` header seen on `/api/auth/signout`.
  final List<String?> signOutAuthHeaders = [];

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
        return _json({'data': user.routines});
      case '/api/workouts/active':
        return _json({'data': user.activeSession});
      case '/api/workouts/calendar':
        return _json({'dates': <String>[]});
      case '/api/workouts/recovery':
        return _json({'data': <Object>[]});
    }
    if (path.endsWith('/previous')) return _json({'data': null});
    return _json({'detail': 'Not found'}, 404);
  }

  @override
  void close({bool force = false}) {}
}
