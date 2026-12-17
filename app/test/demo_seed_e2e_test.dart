@Tags(['e2e'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/api/api_client.dart';
import 'package:syncpos_app/core/storage/session_store.dart';
import 'package:syncpos_app/data/local/app_database.dart';
import 'package:syncpos_app/features/auth/application/session_controller.dart';
import 'package:syncpos_app/features/auth/data/auth_api.dart';
import 'package:syncpos_app/features/catalogue/data/catalogue_remote.dart';
import 'package:syncpos_app/features/catalogue/data/catalogue_repository.dart';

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

void main() {
  final baseUrl =
      Platform.environment['SYNCPOS_E2E_URL'] ?? 'http://localhost:8085';

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('syncpos_seed_e2e_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'Demo manager and cashier login via real API and demo catalogue is searchable offline',
    () async {
      // 1. Verify demo manager login and /api/v1/auth/me role.
      final mgrStore = _FileSessionStore(File('${tempDir.path}/mgr.json'));
      final mgrClient =
          ApiClient(baseUrl: Uri.parse(baseUrl), sessionStore: mgrStore);
      final mgrSession = SessionController(
        store: mgrStore,
        authApi: HttpAuthApi(mgrClient),
      );
      try {
        expect(await mgrSession.login('manager', 'Password123!'), isTrue);
        await mgrSession.restore();
        expect(mgrSession.user, isNotNull);
        expect(mgrSession.user!.isManager, isTrue);
      } finally {
        mgrClient.close();
        mgrSession.dispose();
      }

      // 2. Cashier logs in, refreshes catalogue into persistent SQLite on disk.
      final dbFile = File('${tempDir.path}/cashier_seed.sqlite');
      final cashierStore =
          _FileSessionStore(File('${tempDir.path}/cashier.json'));
      final cashierClient =
          ApiClient(baseUrl: Uri.parse(baseUrl), sessionStore: cashierStore);
      final cashierSession = SessionController(
        store: cashierStore,
        authApi: HttpAuthApi(cashierClient),
      );
      final db1 = AppDatabase(NativeDatabase(dbFile));
      try {
        expect(await cashierSession.login('cashier', 'Password123!'), isTrue);
        await cashierSession.restore();
        expect(cashierSession.user, isNotNull);
        expect(cashierSession.user!.isCashier, isTrue);

        final repo1 = CatalogueRepository(
          local: db1.localCatalogueDao,
          remote: HttpCatalogueRemote(cashierClient),
        );
        await repo1.refresh(full: true);
      } finally {
        cashierClient.close();
        cashierSession.dispose();
        await db1.close();
      }

      // 3. Reopen SQLite from disk with no live HTTP client (offline) and verify demo catalogue.
      final offlineClient = ApiClient(
        baseUrl: Uri.parse('http://127.0.0.1:1'),
        sessionStore: cashierStore,
      );
      final db2 = AppDatabase(NativeDatabase(dbFile));
      try {
        final offlineRepo = CatalogueRepository(
          local: db2.localCatalogueDao,
          remote: HttpCatalogueRemote(offlineClient),
        );
        final categories = await offlineRepo.activeCategories();
        expect(
          categories.map((c) => c.name),
          containsAll(['Boissons', 'Épicerie']),
        );

        final products = await offlineRepo.activeProducts();
        expect(
          products.map((p) => p.barcode),
          containsAll([
            '4006381333931',
            '5901234123457',
            '9780201379624',
            '8801234567893',
          ]),
        );

        final byBarcode = await offlineRepo.search('4006381333931');
        expect(byBarcode.single.name, 'Eau minérale 1.5L');

        final byName = await offlineRepo.search('Sucre');
        expect(byName.single.barcode, '8801234567893');
      } finally {
        offlineClient.close();
        await db2.close();
      }
    },
  );
}

