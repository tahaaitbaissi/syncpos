// ignore_for_file: prefer_initializing_formals

import 'package:flutter/foundation.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/storage/session_store.dart';
import '../data/auth_api.dart';
import '../domain/session_user.dart';

/// Holds the authenticated user, offline-window state and session transitions.
class SessionController extends ChangeNotifier {
  SessionController({
    required SessionStore store,
    required AuthApi authApi,
    DateTime Function()? now,
  }) : _store = store,
       _authApi = authApi,
       _now = now ?? DateTime.now;

  static const offlineWindow = Duration(hours: 12);

  final SessionStore _store;
  final AuthApi _authApi;
  final DateTime Function() _now;

  SessionUser? _user;
  DateTime? _lastAuthenticatedAt;
  bool _initialized = false;
  bool _busy = false;
  String? _error;

  SessionUser? get user => _user;

  bool get initialized => _initialized;

  bool get busy => _busy;

  String? get error => _error;

  bool get isAuthenticated => _user != null;

  bool get isSessionValid {
    final last = _lastAuthenticatedAt;
    if (_user == null || last == null) {
      return false;
    }
    return _now().difference(last) <= offlineWindow;
  }

  Future<void> restore() async {
    final stored = await _store.read();
    if (stored != null) {
      _user = SessionUser.fromJson(stored.user);
      _lastAuthenticatedAt = stored.lastAuthenticatedAt;
      if (_user != null) {
        try {
          final fresh = await _authApi.me();
          _user = fresh;
          await _persist(stored.accessToken, fresh);
        } on ApiException catch (exception) {
          if (exception.isUnauthorized) {
            await _clear();
          }
        } catch (_) {
          // Offline: keep the cached session for the offline window.
        }
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<bool> login(String username, String password) async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final result = await _authApi.login(username, password);
      _user = result.user;
      _lastAuthenticatedAt = _now();
      await _persist(result.accessToken, result.user);
      return true;
    } on ApiException catch (exception) {
      _error = exception.message;
      return false;
    } catch (_) {
      _error = 'Connexion impossible. Vérifiez le réseau.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    _busy = true;
    notifyListeners();
    try {
      await _authApi.logout();
    } catch (_) {
      // Local logout must succeed even when offline.
    } finally {
      await _clear();
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _persist(String accessToken, SessionUser user) async {
    final existing = await _store.read();
    await _store.write(
      StoredSession(
        accessToken: accessToken,
        refreshToken: existing?.refreshToken,
        user: user.toJson(),
        lastAuthenticatedAt: _lastAuthenticatedAt,
      ),
    );
  }

  Future<void> _clear() async {
    _user = null;
    _lastAuthenticatedAt = null;
    _error = null;
    await _store.clear();
  }
}
