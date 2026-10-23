import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class Tokens {
  final String access;
  final String refresh;

  const Tokens({required this.access, required this.refresh});
}

abstract class TokenStore {
  Future<Tokens?> read();
  Future<void> write(Tokens t);
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  final FlutterSecureStorage _storage;
  static const _accessKey = 'auth_access_token';
  static const _refreshKey = 'auth_refresh_token';

  SecureTokenStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<Tokens?> read() async {
    final access = await _storage.read(key: _accessKey);
    final refresh = await _storage.read(key: _refreshKey);
    if (access == null || refresh == null) return null;
    return Tokens(access: access, refresh: refresh);
  }

  @override
  Future<void> write(Tokens t) async {
    await _storage.write(key: _accessKey, value: t.access);
    await _storage.write(key: _refreshKey, value: t.refresh);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }
}

class InMemoryTokenStore implements TokenStore {
  Tokens? _tokens;

  InMemoryTokenStore([this._tokens]);

  @override
  Future<Tokens?> read() async => _tokens;

  @override
  Future<void> write(Tokens t) async {
    _tokens = t;
  }

  @override
  Future<void> clear() async {
    _tokens = null;
  }
}
