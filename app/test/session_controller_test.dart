import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/api/api_exception.dart';
import 'package:syncpos_app/core/storage/session_store.dart';
import 'package:syncpos_app/features/auth/application/session_controller.dart';
import 'package:syncpos_app/features/auth/domain/session_user.dart';

import 'support/fakes.dart';

void main() {
  const cashier = SessionUser(
    id: 2,
    username: 'cashier',
    fullName: 'Karim Bennani',
    role: 'ROLE_CASHIER',
    active: true,
  );

  test('login persists the session and exposes the user', () async {
    final store = FakeSessionStore();
    final api = FakeAuthApi(loginUser: cashier);
    final session = SessionController(store: store, authApi: api);

    final success = await session.login('cashier', 'Password123!');

    expect(success, isTrue);
    expect(session.user?.username, 'cashier');
    expect(session.isSessionValid, isTrue);
    expect(store.session?.accessToken, 'token-cashier');
    expect(store.session?.user?['role'], 'ROLE_CASHIER');
  });

  test('restore keeps a cached session when offline', () async {
    final store = FakeSessionStore(
      StoredSession(
        accessToken: 'token',
        user: cashier.toJson(),
        lastAuthenticatedAt: DateTime(2026, 12, 7, 10),
      ),
    );
    final api = FakeAuthApi(meError: Exception('offline'));
    final session = SessionController(
      store: store,
      authApi: api,
      now: () => DateTime(2026, 12, 7, 12),
    );

    await session.restore();

    expect(session.initialized, isTrue);
    expect(session.user?.username, 'cashier');
    expect(session.isSessionValid, isTrue);
  });

  test('offline window expires after twelve hours', () async {
    final store = FakeSessionStore(
      StoredSession(
        accessToken: 'token',
        user: cashier.toJson(),
        lastAuthenticatedAt: DateTime(2026, 12, 7, 10),
      ),
    );
    final session = SessionController(
      store: store,
      authApi: FakeAuthApi(),
      now: () => DateTime(2026, 12, 7, 23),
    );

    await session.restore();

    expect(session.user, isNotNull);
    expect(session.isSessionValid, isFalse);
  });

  test('unauthorized restore clears the session', () async {
    final store = FakeSessionStore(
      StoredSession(
        accessToken: 'token',
        user: cashier.toJson(),
        lastAuthenticatedAt: DateTime(2026, 12, 7, 10),
      ),
    );
    final session = SessionController(
      store: store,
      authApi: FakeAuthApi(
        meError: const ApiException(
          statusCode: 401,
          code: 'UNAUTHORIZED',
          message: 'Authentication required.',
        ),
      ),
      now: () => DateTime(2026, 12, 7, 11),
    );

    await session.restore();

    expect(session.user, isNull);
    expect(store.session, isNull);
  });

  test('logout clears local state even when the API is offline', () async {
    final store = FakeSessionStore(
      StoredSession(
        accessToken: 'token',
        user: cashier.toJson(),
        lastAuthenticatedAt: DateTime(2026, 12, 7, 10),
      ),
    );
    final session = SessionController(
      store: store,
      authApi: FakeAuthApi(logoutError: Exception('offline')),
      now: () => DateTime(2026, 12, 7, 11),
    );
    await session.restore();

    await session.logout();

    expect(session.user, isNull);
    expect(store.session, isNull);
  });
}
