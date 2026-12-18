import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/api/api_client.dart';
import 'package:syncpos_app/core/storage/session_store.dart';
import 'package:syncpos_app/core/utils/uuid.dart';
import 'package:syncpos_app/data/local/app_database.dart';
import 'package:syncpos_app/features/sync/application/batch_sync_service.dart';
import 'package:syncpos_app/features/sync/data/sync_api.dart';

double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0;
  final idx = ((p / 100.0) * (sorted.length - 1)).ceil().clamp(
    0,
    sorted.length - 1,
  );
  return sorted[idx];
}

void main() {
  test('Measures file-backed SQLite local sale p50/p95/p99, search, and 100-tx batch sync', () async {
    final tempDir = await Directory.systemTemp.createTemp('syncpos_perf_');
    final dbFile = File('${tempDir.path}/perf_syncpos.sqlite');
    final db = AppDatabase(NativeDatabase(dbFile));
    final saleDao = LocalSaleDao(db);
    final catalogueDao = LocalCatalogueDao(db);

    try {
      final now = DateTime.now().toUtc();
      await catalogueDao.upsertCategories([
        LocalCategoriesCompanion.insert(
          id: const Value(1),
          name: 'Boissons',
          updatedAt: now,
        ),
      ]);

      // Seed 500 products with ample stock.
      await catalogueDao.upsertProducts([
        for (var i = 1; i <= 500; i++)
          LocalProductsCompanion.insert(
            id: Value(i),
            categoryId: const Value(1),
            name: 'Produit Perf $i',
            barcode: '88000000${i.toString().padLeft(5, '0')}',
            priceCents: 1500,
            stockQuantity: const Value(10000),
            updatedAt: now,
          ),
      ]);

      // Warm up SQLite + Drift.
      for (var i = 0; i < 5; i++) {
        await saleDao.createSale(
          uuid: generateUuidV4(),
          paymentMethod: 'CASH',
          clientCreatedAt: now,
          reportedTotalCents: 3000,
          totalCents: 3000,
          globalDiscountCents: 0,
          lines: [
            LocalSaleLine(
              productId: (i % 500) + 1,
              productName: 'Produit Perf ${(i % 500) + 1}',
              quantity: 1,
              unitPriceCents: 1500,
              discountCents: 0,
              lineTotalCents: 1500,
            ),
            LocalSaleLine(
              productId: ((i + 1) % 500) + 1,
              productName: 'Produit Perf ${((i + 1) % 500) + 1}',
              quantity: 1,
              unitPriceCents: 1500,
              discountCents: 0,
              lineTotalCents: 1500,
            ),
          ],
        );
        await catalogueDao.search('Produit Perf ${i + 1}');
      }

      // Measure 100 consecutive offline sales (target: p95 < 50 ms).
      final saleLatenciesMs = <double>[];
      for (var i = 0; i < 100; i++) {
        final p1 = (i % 500) + 1;
        final p2 = ((i + 1) % 500) + 1;
        final sw = Stopwatch()..start();
        await saleDao.createSale(
          uuid: generateUuidV4(),
          paymentMethod: 'CASH',
          clientCreatedAt: now,
          reportedTotalCents: 3000,
          totalCents: 3000,
          globalDiscountCents: 0,
          lines: [
            LocalSaleLine(
              productId: p1,
              productName: 'Produit Perf $p1',
              quantity: 1,
              unitPriceCents: 1500,
              discountCents: 0,
              lineTotalCents: 1500,
            ),
            LocalSaleLine(
              productId: p2,
              productName: 'Produit Perf $p2',
              quantity: 1,
              unitPriceCents: 1500,
              discountCents: 0,
              lineTotalCents: 1500,
            ),
          ],
        );
        sw.stop();
        saleLatenciesMs.add(sw.elapsedMicroseconds / 1000.0);
      }

      saleLatenciesMs.sort();
      final saleP50 = _percentile(saleLatenciesMs, 50);
      final saleP95 = _percentile(saleLatenciesMs, 95);
      final saleP99 = _percentile(saleLatenciesMs, 99);
      final saleMax = saleLatenciesMs.last;

      // Measure 50 catalogue searches over 500 products.
      final searchLatenciesMs = <double>[];
      for (var i = 0; i < 50; i++) {
        final query = i.isEven
            ? 'Produit Perf ${i + 10}'
            : '88000000${(i + 10).toString().padLeft(5, '0')}';
        final sw = Stopwatch()..start();
        final hits = await catalogueDao.search(query);
        sw.stop();
        expect(hits, isNotEmpty);
        searchLatenciesMs.add(sw.elapsedMicroseconds / 1000.0);
      }
      searchLatenciesMs.sort();
      final searchP50 = _percentile(searchLatenciesMs, 50);
      final searchP95 = _percentile(searchLatenciesMs, 95);

      // Measure BatchSyncService 100-tx batch build + loopback HTTP + local queue update.
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      try {
        server.listen((req) async {
          final body = await utf8.decoder.bind(req).join();
          final decoded = jsonDecode(body) as Map<String, dynamic>;
          final txs = (decoded['transactions'] as List)
              .cast<Map<String, dynamic>>();
          final results = [
            for (final tx in txs)
              {
                'uuid': tx['uuid'],
                'status': 'ACCEPTED',
                'transaction_uuid': tx['uuid'],
                'total_amount': 30.00,
                'retryable': false,
              },
          ];
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'batch_id': generateUuidV4(),
              'received_at': DateTime.now().toUtc().toIso8601String(),
              'summary': {
                'accepted': txs.length,
                'duplicate': 0,
                'rejected': 0,
                'retry': 0,
              },
              'results': results,
            }),
          );
          await req.response.close();
        });

        final store = _TestSessionStore()
          ..write(
            const StoredSession(
              accessToken: 'perf-token',
              user: {
                'id': 2,
                'username': 'cashier',
                'full_name': 'Karim Bennani',
                'role': 'ROLE_CASHIER',
              },
            ),
          );
        final client = ApiClient(
          baseUrl: Uri.parse('http://127.0.0.1:${server.port}'),
          sessionStore: store,
        );
        final syncService = BatchSyncService(
          local: saleDao,
          api: HttpSyncApi(client),
        );

        final syncSw = Stopwatch()..start();
        final firstBatch = await syncService.syncPending();
        syncSw.stop();
        final sync100Ms = syncSw.elapsedMicroseconds / 1000.0;
        client.close();

        // ignore: avoid_print
        print(
          'PERF_FLUTTER saleP50=${saleP50.toStringAsFixed(2)}ms saleP95=${saleP95.toStringAsFixed(2)}ms saleP99=${saleP99.toStringAsFixed(2)}ms saleMax=${saleMax.toStringAsFixed(2)}ms searchP50=${searchP50.toStringAsFixed(2)}ms searchP95=${searchP95.toStringAsFixed(2)}ms clientSync100=${sync100Ms.toStringAsFixed(2)}ms accepted=${firstBatch.accepted}',
        );

        expect(firstBatch.accepted, 100);
        const enforcePerf = bool.fromEnvironment('ENFORCE_PERF');
        if (enforcePerf) {
          expect(saleP95, lessThan(50.0));
        }
      } finally {
        await server.close(force: true);
      }
    } finally {
      await db.close();
      await tempDir.delete(recursive: true);
    }
  });
}

class _TestSessionStore implements SessionStore {
  StoredSession? _session;

  @override
  Future<void> clear() async => _session = null;

  @override
  Future<StoredSession?> read() async => _session;

  @override
  Future<void> write(StoredSession session) async => _session = session;
}
