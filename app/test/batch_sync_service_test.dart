import 'dart:math';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/api/api_exception.dart';
import 'package:syncpos_app/data/local/app_database.dart';
import 'package:syncpos_app/features/sync/application/batch_sync_service.dart';
import 'package:syncpos_app/features/sync/data/sync_api.dart';

class _FakeSyncApi implements SyncApi {
  _FakeSyncApi(this.handler);

  final Future<SyncBatchOutcome> Function(SyncBatchPayload payload) handler;
  final List<SyncBatchPayload> sent = [];

  @override
  Future<SyncBatchOutcome> send(SyncBatchPayload payload) {
    sent.add(payload);
    return handler(payload);
  }
}

SyncBatchOutcome _outcome(
  SyncBatchPayload payload,
  List<SyncItemOutcome> results,
  DateTime now,
) {
  return SyncBatchOutcome(
    batchId: 'batch-1',
    receivedAt: now,
    results: results,
  );
}

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 12, 8, 12);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.localCatalogueDao.upsertProducts([
      LocalProductsCompanion.insert(
        id: const Value(1),
        name: 'Produit test',
        barcode: '6111000000017',
        priceCents: 100,
        stockQuantity: const Value(1000),
        updatedAt: now,
      ),
    ]);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedSale(String uuid, {DateTime? createdAt}) async {
    await db.localSaleDao.createSale(
      uuid: uuid,
      paymentMethod: 'CASH',
      clientCreatedAt: createdAt ?? now,
      reportedTotalCents: 100,
      totalCents: 100,
      globalDiscountCents: 0,
      lines: const [
        LocalSaleLine(
          productId: 1,
          productName: 'Produit test',
          quantity: 1,
          unitPriceCents: 100,
          discountCents: 0,
          lineTotalCents: 100,
        ),
      ],
      now: now,
    );
  }

  BatchSyncService service(SyncApi api) {
    return BatchSyncService(
      local: db.localSaleDao,
      api: api,
      now: () => now,
      random: Random(7),
    );
  }

  test('applies ACCEPTED, DUPLICATE, REJECTED and RETRY per item', () async {
    await seedSale('sale-a', createdAt: now);
    await seedSale('sale-b', createdAt: now.add(const Duration(seconds: 1)));
    await seedSale('sale-c', createdAt: now.add(const Duration(seconds: 2)));
    await seedSale('sale-d', createdAt: now.add(const Duration(seconds: 3)));

    final api = _FakeSyncApi(
      (payload) async => _outcome(payload, const [
        SyncItemOutcome(uuid: 'sale-a', status: 'ACCEPTED', retryable: false),
        SyncItemOutcome(uuid: 'sale-b', status: 'DUPLICATE', retryable: false),
        SyncItemOutcome(
          uuid: 'sale-c',
          status: 'REJECTED',
          retryable: false,
          message: 'Produit inconnu.',
        ),
        SyncItemOutcome(
          uuid: 'sale-d',
          status: 'RETRY',
          retryable: true,
          message: 'Réessayez.',
        ),
      ], now),
    );

    final result = await service(api).syncPending();

    expect(result.accepted, 1);
    expect(result.duplicate, 1);
    expect(result.rejected, 1);
    expect(result.retry, 1);
    expect(api.sent.single.transactions, hasLength(4));

    expect((await db.localSaleDao.transactionByUuid('sale-a'))?.status, 'SYNCED');
    expect((await db.localSaleDao.transactionByUuid('sale-b'))?.status, 'SYNCED');
    expect((await db.localSaleDao.transactionByUuid('sale-c'))?.status, 'FAILED');
    final retried = await db.localSaleDao.transactionByUuid('sale-d');
    expect(retried?.status, 'PENDING');
    expect(retried?.attemptCount, 1);
    expect(retried!.nextAttemptAt!.isAfter(now), isTrue);
    expect(await db.localSaleDao.pendingCount(), 1);
    expect(
      (await db.localSaleDao.pendingQueue()).map((entry) => entry.transactionUuid),
      containsAll(['sale-c', 'sale-d']),
    );
  });

  test('401 pauses without changing the queue', () async {
    await seedSale('sale-a');
    final api = _FakeSyncApi(
      (payload) async => throw const ApiException(
        statusCode: 401,
        code: 'UNAUTHORIZED',
        message: 'Session expirée.',
      ),
    );

    final result = await service(api).syncPending();

    expect(result.paused, isTrue);
    final transaction = await db.localSaleDao.transactionByUuid('sale-a');
    expect(transaction?.status, 'PENDING');
    expect(transaction?.attemptCount, 0);
    expect(transaction?.nextAttemptAt, isNull);
    expect(await db.localSaleDao.pendingCount(), 1);
  });

  test('503 schedules a jittered retry between 2s and 5m', () async {
    await seedSale('sale-a');
    final api = _FakeSyncApi(
      (payload) async => throw const ApiException(
        statusCode: 503,
        code: 'UNAVAILABLE',
        message: 'Service indisponible.',
      ),
    );

    final result = await service(api).syncPending();

    expect(result.retry, 1);
    final transaction = await db.localSaleDao.transactionByUuid('sale-a');
    expect(transaction?.status, 'PENDING');
    expect(transaction?.attemptCount, 1);
    final delay = transaction!.nextAttemptAt!.difference(now);
    expect(delay.inMilliseconds, greaterThanOrEqualTo(1600));
    expect(delay.inMilliseconds, lessThanOrEqualTo(2400));
  });

  test('builds at most 100 transactions per batch', () async {
    for (var index = 0; index < 101; index++) {
      await seedSale('sale-$index');
    }
    final api = _FakeSyncApi(
      (payload) async => _outcome(
        payload,
        payload.transactions
            .map((transaction) => SyncItemOutcome(
                  uuid: transaction.uuid,
                  status: 'ACCEPTED',
                  retryable: false,
                ))
            .toList(),
        now,
      ),
    );

    final result = await service(api).syncPending();

    expect(api.sent, hasLength(1));
    expect(api.sent.single.transactions, hasLength(100));
    expect(result.accepted, 100);
    expect(await db.localSaleDao.pendingCount(), 1);
  });

  test('does not send a sale that is already synced', () async {
    await seedSale('sale-a');
    await seedSale('sale-b');
    await db.localSaleDao.markSynced('sale-a', now);

    final api = _FakeSyncApi(
      (payload) async => _outcome(
        payload,
        payload.transactions
            .map((transaction) => SyncItemOutcome(
                  uuid: transaction.uuid,
                  status: 'ACCEPTED',
                  retryable: false,
                ))
            .toList(),
        now,
      ),
    );

    await service(api).syncPending();

    expect(api.sent.single.transactions.map((item) => item.uuid), ['sale-b']);
  });
}
