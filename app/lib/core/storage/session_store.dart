import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persisted session data. Tokens are only ever stored through [SessionStore].
class StoredSession {
  const StoredSession({
    required this.accessToken,
    this.refreshToken,
    this.user,
    this.lastAuthenticatedAt,
  });

  final String accessToken;
  final String? refreshToken;
  final Map<String, dynamic>? user;
  final DateTime? lastAuthenticatedAt;

  Map<String, dynamic> toJson() => {
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'user': user,
        'last_authenticated_at': lastAuthenticatedAt?.toIso8601String(),
      };

  static StoredSession? fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return null;
    }
    final accessToken = json['access_token'] as String?;
    if (accessToken == null || accessToken.isEmpty) {
      return null;
    }
    final rawDate = json['last_authenticated_at'] as String?;
    return StoredSession(
      accessToken: accessToken,
      refreshToken: json['refresh_token'] as String?,
      user: (json['user'] as Map?)?.cast<String, dynamic>(),
      lastAuthenticatedAt: rawDate == null ? null : DateTime.tryParse(rawDate),
    );
  }
}

/// Session storage abstraction so tests and platforms can supply different stores.
abstract class SessionStore {
  Future<StoredSession?> read();

  Future<void> write(StoredSession session);

  Future<void> clear();
}

/// Secure implementation backed by the platform keychain/keystore.
class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'syncpos.session';

  final FlutterSecureStorage _storage;

  @override
  Future<StoredSession?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      return StoredSession.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } on FormatException {
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(StoredSession session) {
    return _storage.write(key: _key, value: jsonEncode(session.toJson()));
  }

  @override
  Future<void> clear() {
    return _storage.delete(key: _key);
  }
}
