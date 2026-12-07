import 'package:syncpos_app/core/storage/session_store.dart';
import 'package:syncpos_app/features/auth/data/auth_api.dart';
import 'package:syncpos_app/features/auth/domain/session_user.dart';

class FakeSessionStore implements SessionStore {
  FakeSessionStore([this.session]);

  StoredSession? session;

  @override
  Future<StoredSession?> read() async => session;

  @override
  Future<void> write(StoredSession session) async {
    this.session = session;
  }

  @override
  Future<void> clear() async {
    session = null;
  }
}

class FakeAuthApi implements AuthApi {
  FakeAuthApi({
    this.loginUser,
    this.meUser,
    this.loginError,
    this.meError,
    this.logoutError,
  });

  final SessionUser? loginUser;
  final SessionUser? meUser;
  final Object? loginError;
  final Object? meError;
  final Object? logoutError;

  int loginCalls = 0;
  int meCalls = 0;
  int logoutCalls = 0;

  @override
  Future<AuthResult> login(String username, String password) async {
    loginCalls++;
    if (loginError != null) {
      throw loginError!;
    }
    final user = loginUser;
    if (user == null) {
      throw StateError('No login user configured.');
    }
    return AuthResult(accessToken: 'token-${user.username}', user: user);
  }

  @override
  Future<SessionUser> me() async {
    meCalls++;
    if (meError != null) {
      throw meError!;
    }
    final user = meUser;
    if (user == null) {
      throw StateError('No me user configured.');
    }
    return user;
  }

  @override
  Future<void> logout() async {
    logoutCalls++;
    if (logoutError != null) {
      throw logoutError!;
    }
  }
}
