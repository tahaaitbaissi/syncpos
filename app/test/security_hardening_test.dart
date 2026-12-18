import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/api/api_client.dart';
import 'package:syncpos_app/core/api/api_exception.dart';
import 'package:syncpos_app/core/network/server_reachability.dart';
import 'package:syncpos_app/core/storage/session_store.dart';
import 'package:syncpos_app/data/local/app_database.dart';
import 'package:syncpos_app/features/auth/application/session_controller.dart';
import 'package:syncpos_app/features/auth/data/auth_api.dart';
import 'package:syncpos_app/features/sync/application/batch_sync_service.dart';
import 'package:syncpos_app/features/sync/data/sync_api.dart';

class _MemorySessionStore implements SessionStore {
  StoredSession? _session;

  @override
  Future<StoredSession?> read() async => _session;

  @override
  Future<void> write(StoredSession session) async {
    _session = session;
  }

  @override
  Future<void> clear() async {
    _session = null;
  }
}

void main() {
  test('ApiClient sends X-Request-Id, captures refresh cookie, and coalesces concurrent 401 refreshes', () async {
    var refreshCount = 0;
    var productsAttempts = 0;
    final requestIds = <String>[];

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest req) async {
      final reqId = req.headers.value('X-Request-Id');
      if (reqId != null) {
        requestIds.add(reqId);
      }

      if (req.uri.path == '/api/v1/auth/login') {
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..headers.add(
            HttpHeaders.setCookieHeader,
            'refresh_token=rt-initial-1; Path=/api/v1/auth; HttpOnly; SameSite=Strict',
          )
          ..write(
            jsonEncode({
              'access_token': 'expired-access-token',
              'token_type': 'Bearer',
              'expires_in': 900,
              'user': {
                'id': 2,
                'username': 'cashier',
                'full_name': 'Karim Bennani',
                'role': 'ROLE_CASHIER',
              },
            }),
          );
      } else if (req.uri.path == '/api/v1/auth/refresh') {
        refreshCount++;
        final cookie = req.headers.value(HttpHeaders.cookieHeader) ?? '';
        if (!cookie.contains('refresh_token=rt-initial-1')) {
          req.response.statusCode = HttpStatus.unauthorized;
        } else {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..headers.add(
              HttpHeaders.setCookieHeader,
              'refresh_token=rt-rotated-2; Path=/api/v1/auth; HttpOnly; SameSite=Strict',
            )
            ..write(
              jsonEncode({
                'access_token': 'fresh-access-token',
                'token_type': 'Bearer',
                'expires_in': 900,
                'user': {
                  'id': 2,
                  'username': 'cashier',
                  'full_name': 'Karim Bennani',
                  'role': 'ROLE_CASHIER',
                },
              }),
            );
        }
      } else if (req.uri.path == '/api/v1/products') {
        productsAttempts++;
        final auth = req.headers.value(HttpHeaders.authorizationHeader);
        if (auth == 'Bearer fresh-access-token') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'items': []}));
        } else {
          req.response
            ..statusCode = HttpStatus.unauthorized
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({'error_code': 'UNAUTHORIZED', 'message': 'Expired'}),
            );
        }
      } else {
        req.response.statusCode = HttpStatus.notFound;
      }
      await req.response.close();
    });

    final store = _MemorySessionStore();
    final baseUrl = Uri.parse(
      'http://${server.address.address}:${server.port}',
    );
    final client = ApiClient(baseUrl: baseUrl, sessionStore: store);
    final session = SessionController(
      store: store,
      authApi: HttpAuthApi(client),
    );

    try {
      expect(await session.login('cashier', 'Password123!'), isTrue);
      final storedAfterLogin = await store.read();
      expect(storedAfterLogin?.refreshToken, 'rt-initial-1');

      // Fire 3 concurrent requests with the expired token: only 1 refresh call must occur.
      final results = await Future.wait([
        client.get('/api/v1/products'),
        client.get('/api/v1/products'),
        client.get('/api/v1/products'),
      ]);
      expect(results.length, 3);
      expect(refreshCount, 1);
      expect(productsAttempts, 6); // 3 initial 401s + 3 single retries
      expect(requestIds.length, greaterThanOrEqualTo(5));

      final storedAfterRefresh = await store.read();
      expect(storedAfterRefresh?.accessToken, 'fresh-access-token');
      expect(storedAfterRefresh?.refreshToken, 'rt-rotated-2');
    } finally {
      client.close();
      session.dispose();
      await server.close(force: true);
    }
  });

  test('Failed refresh throws 401 once (no loop) and preserves BatchSyncService offline queue', () async {
    var refreshCalls = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest req) async {
      if (req.uri.path == '/api/v1/auth/refresh') {
        refreshCalls++;
      }
      req.response
        ..statusCode = HttpStatus.unauthorized
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({'error_code': 'UNAUTHORIZED', 'message': 'Revoked'}),
        );
      await req.response.close();
    });

    final store = _MemorySessionStore();
    await store.write(
      StoredSession(
        accessToken: 'expired-token',
        refreshToken: 'revoked-refresh-token',
        lastAuthenticatedAt: DateTime.now(),
      ),
    );
    final baseUrl = Uri.parse(
      'http://${server.address.address}:${server.port}',
    );
    final client = ApiClient(baseUrl: baseUrl, sessionStore: store);
    final db = AppDatabase(NativeDatabase.memory());
    final now = DateTime.utc(2026, 12, 15, 20);

    try {
      await db.localCatalogueDao.upsertProducts([
        LocalProductsCompanion.insert(
          id: const Value(1),
          name: 'Eau',
          barcode: '4006381333931',
          priceCents: 650,
          stockQuantity: const Value(10),
          updatedAt: now,
        ),
      ]);
      await db.localSaleDao.createSale(
        uuid: 'offline-sale-1',
        paymentMethod: 'CASH',
        clientCreatedAt: now,
        reportedTotalCents: 650,
        totalCents: 650,
        globalDiscountCents: 0,
        lines: const [
          LocalSaleLine(
            productId: 1,
            productName: 'Eau',
            quantity: 1,
            unitPriceCents: 650,
            discountCents: 0,
            lineTotalCents: 650,
          ),
        ],
        now: now,
      );

      final syncService = BatchSyncService(
        local: db.localSaleDao,
        api: HttpSyncApi(client),
        now: () => now,
      );

      final outcome = await syncService.syncPending();
      expect(outcome.paused, isTrue);
      expect(refreshCalls, 1);
      expect(await db.localSaleDao.pendingCount(), 1);

      await expectLater(
        () => client.get('/api/v1/products'),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
    } finally {
      client.close();
      await db.close();
      await server.close(force: true);
    }
  });

  test('SessionController.logout sends refresh cookie, clears SessionStore, and revokes session', () async {
    String? logoutAuth;
    String? logoutCookie;
    var revoked = false;

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest req) async {
      if (req.uri.path == '/api/v1/auth/logout') {
        logoutAuth = req.headers.value(HttpHeaders.authorizationHeader);
        logoutCookie = req.headers.value(HttpHeaders.cookieHeader);
        revoked = true;
        req.response.statusCode = HttpStatus.noContent;
      } else if (req.uri.path == '/api/v1/auth/refresh') {
        req.response.statusCode = revoked
            ? HttpStatus.unauthorized
            : HttpStatus.ok;
      } else {
        req.response.statusCode = HttpStatus.notFound;
      }
      await req.response.close();
    });

    final store = _MemorySessionStore();
    await store.write(
      StoredSession(
        accessToken: 'active-access-token',
        refreshToken: 'active-refresh-token',
        user: const {
          'id': 2,
          'username': 'cashier',
          'full_name': 'Karim Bennani',
          'role': 'ROLE_CASHIER',
        },
        lastAuthenticatedAt: DateTime.now(),
      ),
    );
    final baseUrl = Uri.parse(
      'http://${server.address.address}:${server.port}',
    );
    final client = ApiClient(baseUrl: baseUrl, sessionStore: store);
    final session = SessionController(
      store: store,
      authApi: HttpAuthApi(client),
    );
    try {
      await session.logout();
      expect(logoutAuth, 'Bearer active-access-token');
      expect(logoutCookie, contains('refresh_token=active-refresh-token'));
      expect(revoked, isTrue);
      expect(await store.read(), isNull);
    } finally {
      client.close();
      session.dispose();
      await server.close(force: true);
    }
  });

  test('ServerReachability distinguishes reachable, unhealthy, and unreachable states', () async {
    var statusCode = HttpStatus.ok;
    var healthStatus = 'UP';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest req) async {
      if (req.uri.path == '/actuator/health/readiness') {
        req.response
          ..statusCode = statusCode
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'status': healthStatus}));
      } else {
        req.response.statusCode = HttpStatus.notFound;
      }
      await req.response.close();
    });

    final baseUrl = Uri.parse(
      'http://${server.address.address}:${server.port}',
    );
    final probe = ServerReachability(
      baseUrl: baseUrl,
      timeout: const Duration(milliseconds: 500),
    );
    try {
      expect(await probe.check(), BackendStatus.reachable);

      statusCode = HttpStatus.serviceUnavailable;
      healthStatus = 'OUT_OF_SERVICE';
      expect(await probe.check(), BackendStatus.unhealthy);

      await server.close(force: true);
      expect(await probe.check(), BackendStatus.unreachable);
    } finally {
      probe.close();
    }
  });
}
