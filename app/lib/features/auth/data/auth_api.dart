import '../../../core/api/api_client.dart';
import '../domain/session_user.dart';

/// Result of a successful login.
class AuthResult {
  const AuthResult({required this.accessToken, required this.user});

  final String accessToken;
  final SessionUser user;
}

/// Authentication boundary used by [SessionController].
abstract class AuthApi {
  Future<AuthResult> login(String username, String password);

  Future<SessionUser> me();

  Future<void> logout();
}

/// HTTP implementation backed by the SyncPOS API.
class HttpAuthApi implements AuthApi {
  const HttpAuthApi(this._client);

  final ApiClient _client;

  @override
  Future<AuthResult> login(String username, String password) async {
    final body = await _client.post(
      '/api/v1/auth/login',
      body: {'username': username, 'password': password},
    );
    final map = (body as Map).cast<String, dynamic>();
    final accessToken = map['access_token'] as String?;
    final user = SessionUser.fromJson((map['user'] as Map?)?.cast<String, dynamic>());
    if (accessToken == null || user == null) {
      throw StateError('The login response is incomplete.');
    }
    return AuthResult(accessToken: accessToken, user: user);
  }

  @override
  Future<SessionUser> me() async {
    final body = await _client.get('/api/v1/auth/me');
    final user = SessionUser.fromJson((body as Map?)?.cast<String, dynamic>());
    if (user == null) {
      throw StateError('The profile response is incomplete.');
    }
    return user;
  }

  @override
  Future<void> logout() async {
    await _client.post('/api/v1/auth/logout');
  }
}
