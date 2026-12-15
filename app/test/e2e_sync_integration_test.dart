@Tags(['e2e'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/api/api_client.dart';
import 'package:syncpos_app/core/storage/session_store.dart';
import 'package:syncpos_app/core/utils/uuid.dart';
import 'package:syncpos_app/data/local/app_database.dart';
import 'package:syncpos_app/features/auth/application/session_controller.dart';
import 'package:syncpos_app/features/auth/data/auth_api.dart';
import 'package:syncpos_app/features/catalogue/data/catalogue_remote.dart';
import 'package:syncpos_app/features/catalogue/data/catalogue_repository.dart';
import 'package:syncpos_app/features/manager/data/manager_repository.dart';
import 'package:syncpos_app/features/manager/data/report_repository.dart';
import 'package:syncpos_app/features/sync/application/batch_sync_service.dart';
import 'package:syncpos_app/features/sync/data/sync_api.dart';

/// File-backed [SessionStore] so headless E2E tests persist tokens across restarts.
class _FileSessionStore implements SessionStore {
  _FileSessionStore(this.file);

  final File file;

  @override
  Future<StoredSession?> read() async {
    if (!await file.exists()) {
      return null;
    }
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) {
      return null;
    }
    return StoredSession.fromJson(
      (jsonDecode(raw) as Map).cast<String, dynamic>(),
    );
  }

  @override
  Future<void> write(StoredSession session) async {
    await file.writeAsString(jsonEncode(session.toJson()), flush: true);
  }

  @override
  Future<void> clear() async {
    if (await file.exists()) {
      await file.delete();
    }
  }
}

class _DeviceStack {
  _DeviceStack({
    required this.baseUrl,
    required this.dbFile,
    required this.sessionFile,
  })  : store = _FileSessionStore(sessionFile),
        db = AppDatabase(NativeDatabase(dbFile)) {
    client = ApiClient(baseUrl: Uri.parse(baseUrl), sessionStore: store);
    authApi = HttpAuthApi(client);
    session = SessionController(store: store, authApi: authApi);
    catalogue = CatalogueRepository(
      local: db.localCatalogueDao,
      remote: HttpCatalogueRemote(client),
    );
    syncApi = HttpSyncApi(client);
    syncService = BatchSyncService(local: db.localSaleDao, api: syncApi);
    manager = HttpManagerRepository(client);
    reports = HttpReportRepository(client);
  }

  final String baseUrl;
  final File dbFile;
  final File sessionFile;
  final _FileSessionStore store;
  final AppDatabase db;
  late final ApiClient client;
  late final HttpAuthApi authApi;
  late final SessionController session;
  late final CatalogueRepository catalogue;
  late final HttpSyncApi syncApi;
  late final BatchSyncService syncService;
  late final HttpManagerRepository manager;
  late final HttpReportRepository reports;

  Future<void> dispose() async {
    client.close();
    await db.close();
  }
}

int _barcodeCounter = DateTime.now().millisecondsSinceEpoch % 1000000;

String _nextEan13() {
  _barcodeCounter++;
  final base12 = '200${_barcodeCounter.toString().padLeft(9, '0')}';
  var sum = 0;
  for (var i = 0; i < 12; i++) {
    final digit = int.parse(base12[i]);
    sum += (i % 2 == 0) ? digit : digit * 3;
  }
  final check = (10 - (sum % 10)) % 10;
  return '$base12$check';
}

Future<int> _createProductOnServer(
  HttpManagerRepository manager, {
  required String name,
  required int priceCents,
  required int stockQuantity,
}) async {
  final barcode = _nextEan13();
  await manager.createProduct(
    categoryId: 1,
    name: name,
    barcode: barcode,
    priceCents: priceCents,
    stockQuantity: stockQuantity,
  );
  final products = await manager.fetchProducts(query: barcode);
  final created = products.firstWhere((p) => p.barcode == barcode);
  return created.id;
}

Future<int> _fetchServerStock(ApiClient client, int productId) async {
  final body = await client.get('/api/v1/products/$productId/stock');
  return ((body as Map)['stock_quantity'] as num).toInt();
}

void main() {
  final baseUrl =
      Platform.environment['SYNCPOS_E2E_URL'] ?? 'http://localhost:8085';

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('syncpos_e2e_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'E2E-01: cashier login, offline sale, app restart, reconnect, sync, report check',
    () async {
      final dbFile = File('${tempDir.path}/cashier.sqlite');
      final sessionFile = File('${tempDir.path}/cashier_session.json');
      final managerSessionFile = File('${tempDir.path}/manager_session.json');

      // Manager creates a dedicated test product and captures baseline sales report.
      final managerStore = _FileSessionStore(managerSessionFile);
      final managerClient =
          ApiClient(baseUrl: Uri.parse(baseUrl), sessionStore: managerStore);
      final managerSession = SessionController(
        store: managerStore,
        authApi: HttpAuthApi(managerClient),
      );
      final managerRepo = HttpManagerRepository(managerClient);
      final reportRepo = HttpReportRepository(managerClient);

      expect(await managerSession.login('manager', 'Password123!'), isTrue);
      final productId = await _createProductOnServer(
        managerRepo,
        name: 'E2E-01 Mineral Water',
        priceCents: 1500,
        stockQuantity: 10,
      );
      final today = DateTime.now().toUtc();
      final baselineReport = await reportRepo.fetchSales(
        from: today.subtract(const Duration(days: 1)),
        to: today.add(const Duration(days: 1)),
        groupBy: 'day',
      );

      // 1. Cashier logs in and refreshes catalogue into real SQLite on disk.
      final stack1 = _DeviceStack(
        baseUrl: baseUrl,
        dbFile: dbFile,
        sessionFile: sessionFile,
      );
      expect(await stack1.session.login('cashier', 'Password123!'), isTrue);
      await stack1.catalogue.refresh(full: true);

      final cachedProducts = await stack1.catalogue.activeProducts();
      final cachedProduct =
          cachedProducts.firstWhere((product) => product.id == productId);
      expect(cachedProduct.stockQuantity, 10);

      // 2. Offline sale (2 units @ 15.00 = 30.00 = 3000 cents).
      final saleUuid = generateUuidV4();
      final now = DateTime.now().toUtc();
      await stack1.db.localSaleDao.createSale(
        uuid: saleUuid,
        paymentMethod: 'CASH',
        clientCreatedAt: now,
        reportedTotalCents: 3000,
        totalCents: 3000,
        globalDiscountCents: 0,
        lines: [
          LocalSaleLine(
            productId: productId,
            productName: cachedProduct.name,
            quantity: 2,
            unitPriceCents: 1500,
            discountCents: 0,
            lineTotalCents: 3000,
          ),
        ],
        now: now,
      );
      expect(await stack1.db.localSaleDao.pendingCount(), 1);

      // 3. Simulate app restart: close SQLite and HTTP client completely.
      await stack1.dispose();

      // 4. Reopen from the exact same SQLite + session files on disk.
      final stack2 = _DeviceStack(
        baseUrl: baseUrl,
        dbFile: dbFile,
        sessionFile: sessionFile,
      );
      try {
        await stack2.session.restore();
        expect(stack2.session.isAuthenticated, isTrue);

        final pendingBeforeSync =
            await stack2.db.localSaleDao.pendingTransactions(
          limit: 100,
          now: DateTime.now().toUtc().add(const Duration(seconds: 1)),
        );
        expect(pendingBeforeSync.map((t) => t.uuid), [saleUuid]);

        // 5. Reconnect and sync.
        final syncResult = await stack2.syncService.syncPending();
        expect(syncResult.paused, isFalse);
        expect(syncResult.accepted, 1);
        expect(syncResult.rejected, 0);
        expect(syncResult.retry, 0);

        final syncedTx =
            await stack2.db.localSaleDao.transactionByUuid(saleUuid);
        expect(syncedTx, isNotNull);
        expect(syncedTx!.status, 'SYNCED');
        expect(await stack2.db.localSaleDao.pendingCount(), 0);

        // 6. Verify central stock and sales report on the real server.
        expect(await _fetchServerStock(managerClient, productId), 8);

        final afterReport = await reportRepo.fetchSales(
          from: today.subtract(const Duration(days: 1)),
          to: today.add(const Duration(days: 1)),
          groupBy: 'day',
        );
        expect(
          afterReport.totals.transactionCount,
          baselineReport.totals.transactionCount + 1,
        );
        expect(afterReport.totals.netCents, baselineReport.totals.netCents + 3000);
      } finally {
        await stack2.dispose();
        managerClient.close();
        managerSession.dispose();
      }
    },
  );

  test(
    'E2E-02: two devices sell the last unit concurrently; one accepted, one rejected, stock never negative',
    () async {
      final managerStore =
          _FileSessionStore(File('${tempDir.path}/mgr_e2e02.json'));
      final managerClient =
          ApiClient(baseUrl: Uri.parse(baseUrl), sessionStore: managerStore);
      final managerSession = SessionController(
        store: managerStore,
        authApi: HttpAuthApi(managerClient),
      );
      final managerRepo = HttpManagerRepository(managerClient);

      expect(await managerSession.login('manager', 'Password123!'), isTrue);
      final productId = await _createProductOnServer(
        managerRepo,
        name: 'E2E-02 Last Unit',
        priceCents: 1000,
        stockQuantity: 1,
      );

      final deviceA = _DeviceStack(
        baseUrl: baseUrl,
        dbFile: File('${tempDir.path}/deviceA.sqlite'),
        sessionFile: File('${tempDir.path}/deviceA_session.json'),
      );
      final deviceB = _DeviceStack(
        baseUrl: baseUrl,
        dbFile: File('${tempDir.path}/deviceB.sqlite'),
        sessionFile: File('${tempDir.path}/deviceB_session.json'),
      );

      try {
        expect(await deviceA.session.login('cashier', 'Password123!'), isTrue);
        expect(await deviceB.session.login('cashier', 'Password123!'), isTrue);
        await deviceA.catalogue.refresh(full: true);
        await deviceB.catalogue.refresh(full: true);

        final now = DateTime.now().toUtc();
        final uuidA = generateUuidV4();
        final uuidB = generateUuidV4();

        for (final pair in [(deviceA, uuidA), (deviceB, uuidB)]) {
          await pair.$1.db.localSaleDao.createSale(
            uuid: pair.$2,
            paymentMethod: 'CASH',
            clientCreatedAt: now,
            reportedTotalCents: 1000,
            totalCents: 1000,
            globalDiscountCents: 0,
            lines: [
              LocalSaleLine(
                productId: productId,
                productName: 'E2E-02 Last Unit',
                quantity: 1,
                unitPriceCents: 1000,
                discountCents: 0,
                lineTotalCents: 1000,
              ),
            ],
            now: now,
          );
        }

        final results = await Future.wait([
          deviceA.syncService.syncPending(),
          deviceB.syncService.syncPending(),
        ]);

        final totalAccepted = results[0].accepted + results[1].accepted;
        final totalRejected = results[0].rejected + results[1].rejected;
        expect(totalAccepted, 1);
        expect(totalRejected, 1);

        final serverStock = await _fetchServerStock(managerClient, productId);
        expect(serverStock, 0);

        final txA = await deviceA.db.localSaleDao.transactionByUuid(uuidA);
        final txB = await deviceB.db.localSaleDao.transactionByUuid(uuidB);
        expect({txA!.status, txB!.status}, {'SYNCED', 'FAILED'});
      } finally {
        await deviceA.dispose();
        await deviceB.dispose();
        managerClient.close();
        managerSession.dispose();
      }
    },
  );

  test(
    'E2E-03: replaying the same batch returns DUPLICATE with no second stock decrement',
    () async {
      final stack = _DeviceStack(
        baseUrl: baseUrl,
        dbFile: File('${tempDir.path}/e2e03.sqlite'),
        sessionFile: File('${tempDir.path}/e2e03_session.json'),
      );
      final managerStore =
          _FileSessionStore(File('${tempDir.path}/mgr_e2e03.json'));
      final managerClient =
          ApiClient(baseUrl: Uri.parse(baseUrl), sessionStore: managerStore);
      final managerSession = SessionController(
        store: managerStore,
        authApi: HttpAuthApi(managerClient),
      );

      try {
        expect(await managerSession.login('manager', 'Password123!'), isTrue);
        final productId = await _createProductOnServer(
          HttpManagerRepository(managerClient),
          name: 'E2E-03 Replay Product',
          priceCents: 1200,
          stockQuantity: 10,
        );

        expect(await stack.session.login('cashier', 'Password123!'), isTrue);
        final now = DateTime.now().toUtc();
        final saleUuid = generateUuidV4();
        final payload = SyncBatchPayload(
          deviceId: 'POS-E2E-03',
          syncTimestamp: now,
          transactions: [
            SyncTransactionPayload(
              uuid: saleUuid,
              clientCreatedAt: now,
              reportedTotalCents: 2400,
              globalDiscountCents: 0,
              paymentMethod: 'CASH',
              lines: [
                SyncLinePayload(
                  productId: productId,
                  quantity: 2,
                  unitPriceCents: 1200,
                  discountCents: 0,
                ),
              ],
            ),
          ],
        );

        final first = await stack.syncApi.send(payload);
        expect(first.results.single.status, 'ACCEPTED');
        expect(await _fetchServerStock(managerClient, productId), 8);

        final replay = await stack.syncApi.send(payload);
        expect(replay.results.single.status, 'DUPLICATE');
        expect(await _fetchServerStock(managerClient, productId), 8);
      } finally {
        await stack.dispose();
        managerClient.close();
        managerSession.dispose();
      }
    },
  );

  test(
    'E2E-04: expired/invalid JWT pauses sync, preserves queue, and re-login restores sync',
    () async {
      final stack = _DeviceStack(
        baseUrl: baseUrl,
        dbFile: File('${tempDir.path}/e2e04.sqlite'),
        sessionFile: File('${tempDir.path}/e2e04_session.json'),
      );
      final managerStore =
          _FileSessionStore(File('${tempDir.path}/mgr_e2e04.json'));
      final managerClient =
          ApiClient(baseUrl: Uri.parse(baseUrl), sessionStore: managerStore);
      final managerSession = SessionController(
        store: managerStore,
        authApi: HttpAuthApi(managerClient),
      );

      try {
        expect(await managerSession.login('manager', 'Password123!'), isTrue);
        final productId = await _createProductOnServer(
          HttpManagerRepository(managerClient),
          name: 'E2E-04 Auth Expiry',
          priceCents: 500,
          stockQuantity: 5,
        );

        expect(await stack.session.login('cashier', 'Password123!'), isTrue);
        await stack.catalogue.refresh(full: true);

        final now = DateTime.now().toUtc();
        final saleUuid = generateUuidV4();
        await stack.db.localSaleDao.createSale(
          uuid: saleUuid,
          paymentMethod: 'CASH',
          clientCreatedAt: now,
          reportedTotalCents: 500,
          totalCents: 500,
          globalDiscountCents: 0,
          lines: [
            LocalSaleLine(
              productId: productId,
              productName: 'E2E-04 Auth Expiry',
              quantity: 1,
              unitPriceCents: 500,
              discountCents: 0,
              lineTotalCents: 500,
            ),
          ],
          now: now,
        );

        // Replace stored access token with a genuinely expired, validly signed HS256 JWT
        // to trigger a real ExpiredJwtException -> 401 from Spring Security.
        final jwtSecret = Platform.environment['SYNCPOS_JWT_SECRET'] ??
            'local-development-only-secret-change-me-32';
        final expiredJwt = _createExpiredHs256Jwt(
          secret: jwtSecret,
          subject: '2',
          username: 'cashier',
          role: 'ROLE_CASHIER',
        );
        final current = await stack.store.read();
        await stack.store.write(
          StoredSession(
            accessToken: expiredJwt,
            user: current?.user,
            lastAuthenticatedAt: current?.lastAuthenticatedAt,
          ),
        );

        final pausedResult = await stack.syncService.syncPending();
        expect(pausedResult.paused, isTrue);
        expect(await stack.db.localSaleDao.pendingCount(), 1);
        final queuedTx =
            await stack.db.localSaleDao.transactionByUuid(saleUuid);
        expect(queuedTx!.status, 'PENDING');

        // Re-login restores valid JWT and syncs the preserved queue.
        expect(await stack.session.login('cashier', 'Password123!'), isTrue);
        final resumedResult = await stack.syncService.syncPending();
        expect(resumedResult.paused, isFalse);
        expect(resumedResult.accepted, 1);
        expect(await stack.db.localSaleDao.pendingCount(), 0);
        expect(await _fetchServerStock(managerClient, productId), 4);
      } finally {
        await stack.dispose();
        managerClient.close();
        managerSession.dispose();
      }
    },
  );

  test(
    'E2E-05: manager adjusts stock, cashier refreshes catalogue, next sale uses new stock',
    () async {
      final stack = _DeviceStack(
        baseUrl: baseUrl,
        dbFile: File('${tempDir.path}/e2e05.sqlite'),
        sessionFile: File('${tempDir.path}/e2e05_session.json'),
      );
      final managerStore =
          _FileSessionStore(File('${tempDir.path}/mgr_e2e05.json'));
      final managerClient =
          ApiClient(baseUrl: Uri.parse(baseUrl), sessionStore: managerStore);
      final managerSession = SessionController(
        store: managerStore,
        authApi: HttpAuthApi(managerClient),
      );
      final managerRepo = HttpManagerRepository(managerClient);

      try {
        expect(await managerSession.login('manager', 'Password123!'), isTrue);
        final productId = await _createProductOnServer(
          managerRepo,
          name: 'E2E-05 Restock',
          priceCents: 800,
          stockQuantity: 5,
        );

        expect(await stack.session.login('cashier', 'Password123!'), isTrue);
        await stack.catalogue.refresh(full: true);
        var localProduct = (await stack.catalogue.activeProducts())
            .firstWhere((p) => p.id == productId);
        expect(localProduct.stockQuantity, 5);

        // Manager adds +7 units (5 -> 12).
        final newServerStock =
            await managerRepo.adjustStock(productId, 7, 'E2E-05 restock');
        expect(newServerStock, 12);

        // Cashier refreshes catalogue and sees 12 locally.
        await stack.catalogue.refresh(full: true);
        localProduct = (await stack.catalogue.activeProducts())
            .firstWhere((p) => p.id == productId);
        expect(localProduct.stockQuantity, 12);

        // Cashier sells 10 units offline (would fail if stock were still 5) and syncs.
        final now = DateTime.now().toUtc();
        final saleUuid = generateUuidV4();
        await stack.db.localSaleDao.createSale(
          uuid: saleUuid,
          paymentMethod: 'CARD',
          clientCreatedAt: now,
          reportedTotalCents: 8000,
          totalCents: 8000,
          globalDiscountCents: 0,
          lines: [
            LocalSaleLine(
              productId: productId,
              productName: localProduct.name,
              quantity: 10,
              unitPriceCents: 800,
              discountCents: 0,
              lineTotalCents: 8000,
            ),
          ],
          now: now,
        );

        final syncResult = await stack.syncService.syncPending();
        expect(syncResult.accepted, 1);
        expect(await _fetchServerStock(managerClient, productId), 2);
      } finally {
        await stack.dispose();
        managerClient.close();
        managerSession.dispose();
      }
    },
  );
}

String _createExpiredHs256Jwt({
  required String secret,
  required String subject,
  required String username,
  required String role,
}) {
  String b64Url(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
  final header = b64Url(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})));
  final payload = b64Url(
    utf8.encode(
      jsonEncode({
        'sub': subject,
        'username': username,
        'role': role,
        'iat': nowSec - 3600,
        'exp': nowSec - 60,
      }),
    ),
  );
  final signingInput = '$header.$payload';
  final sig = _hmacSha256(utf8.encode(secret), utf8.encode(signingInput));
  return '$signingInput.${b64Url(sig)}';
}

Uint8List _hmacSha256(List<int> key, List<int> message) {
  const blockSize = 64;
  var normalizedKey = key.length > blockSize ? _sha256(key) : key;
  final paddedKey = Uint8List(blockSize)..setAll(0, normalizedKey);
  final oKeyPad = Uint8List(blockSize);
  final iKeyPad = Uint8List(blockSize);
  for (var i = 0; i < blockSize; i++) {
    oKeyPad[i] = paddedKey[i] ^ 0x5c;
    iKeyPad[i] = paddedKey[i] ^ 0x36;
  }
  final inner = _sha256([...iKeyPad, ...message]);
  return _sha256([...oKeyPad, ...inner]);
}

Uint8List _sha256(List<int> data) {
  const k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];
  final h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  int rotr(int x, int n) => ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

  final bitLen = data.length * 8;
  final padded = <int>[...data, 0x80];
  while (padded.length % 64 != 56) {
    padded.add(0);
  }
  for (var shift = 56; shift >= 0; shift -= 8) {
    padded.add((bitLen >> shift) & 0xff);
  }

  final w = List<int>.filled(64, 0);
  for (var offset = 0; offset < padded.length; offset += 64) {
    for (var i = 0; i < 16; i++) {
      final j = offset + i * 4;
      w[i] = (padded[j] << 24) |
          (padded[j + 1] << 16) |
          (padded[j + 2] << 8) |
          padded[j + 3];
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e) & g);
      final temp1 = (hh + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;
      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }
    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }

  final out = Uint8List(32);
  for (var i = 0; i < 8; i++) {
    out[i * 4] = (h[i] >> 24) & 0xff;
    out[i * 4 + 1] = (h[i] >> 16) & 0xff;
    out[i * 4 + 2] = (h[i] >> 8) & 0xff;
    out[i * 4 + 3] = h[i] & 0xff;
  }
  return out;
}

