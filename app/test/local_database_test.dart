import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/data/local/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedProduct({int stock = 5}) async {
    final now = DateTime(2026, 12, 7);
    await db.localCatalogueDao.upsertCategories([
      LocalCategoriesCompanion.insert(
        id: const Value(1),
        name: 'Boissons',
        updatedAt: now,
      ),
    ]);
    await db.localCatalogueDao.upsertProducts([
      LocalProductsCompanion.insert(
        id: const Value(1),
        categoryId: const Value(1),
        name: 'Eau minérale',
        barcode: '4006381333931',
        priceCents: 650,
        stockQuantity: Value(stock),
        updatedAt: now,
      ),
    ]);
  }

  LocalSaleLine line({int quantity = 2}) {
    return LocalSaleLine(
      productId: 1,
      productName: 'Eau minérale',
      quantity: quantity,
      unitPriceCents: 650,
      discountCents: 0,
      lineTotalCents: 650 * quantity,
    );
  }

  test('commits a sale, lines, stock movement and queue entry atomically', () async {
    await seedProduct(stock: 5);

    await db.localSaleDao.createSale(
      uuid: 'sale-1',
      paymentMethod: 'CASH',
      clientCreatedAt: DateTime(2026, 12, 7, 10),
      reportedTotalCents: 1300,
      totalCents: 1300,
      globalDiscountCents: 0,
      lines: [line()],
      now: DateTime(2026, 12, 7, 10),
    );

    final transaction = await db.localSaleDao.transactionByUuid('sale-1');
    final lines = await db.localSaleDao.linesFor('sale-1');
    final queue = await db.localSaleDao.pendingQueue();
    final product = await (db.select(db.localProducts)
          ..where((table) => table.id.equals(1)))
        .getSingle();
    final movements = await db.select(db.localStockMovements).get();

    expect(transaction, isNotNull);
    expect(transaction!.status, 'PENDING');
    expect(transaction.totalCents, 1300);
    expect(lines, hasLength(1));
    expect(lines.single.quantity, 2);
    expect(queue, hasLength(1));
    expect(queue.single.transactionUuid, 'sale-1');
    expect(product.stockQuantity, 3);
    expect(movements, hasLength(1));
    expect(movements.single.quantityDelta, -2);
  });

  test('insufficient local stock rolls the whole sale back', () async {
    await seedProduct(stock: 1);

    await expectLater(
      db.localSaleDao.createSale(
        uuid: 'sale-2',
        paymentMethod: 'CASH',
        clientCreatedAt: DateTime(2026, 12, 7, 10),
        reportedTotalCents: 1300,
        totalCents: 1300,
        globalDiscountCents: 0,
        lines: [line(quantity: 2)],
      ),
      throwsA(isA<LocalSaleException>()),
    );

    expect(await db.localSaleDao.transactionByUuid('sale-2'), isNull);
    expect(await db.localSaleDao.linesFor('sale-2'), isEmpty);
    expect(await db.localSaleDao.pendingQueue(), isEmpty);
    final product = await (db.select(db.localProducts)
          ..where((table) => table.id.equals(1)))
        .getSingle();
    expect(product.stockQuantity, 1);
  });

  test('pending queue is ordered deterministically', () async {
    await seedProduct(stock: 10);

    await db.localSaleDao.createSale(
      uuid: 'sale-a',
      paymentMethod: 'CASH',
      clientCreatedAt: DateTime(2026, 12, 7, 10),
      reportedTotalCents: 650,
      totalCents: 650,
      globalDiscountCents: 0,
      lines: [line(quantity: 1)],
      now: DateTime(2026, 12, 7, 10),
    );
    await db.localSaleDao.createSale(
      uuid: 'sale-b',
      paymentMethod: 'CARD',
      clientCreatedAt: DateTime(2026, 12, 7, 11),
      reportedTotalCents: 650,
      totalCents: 650,
      globalDiscountCents: 0,
      lines: [line(quantity: 1)],
      now: DateTime(2026, 12, 7, 11),
    );

    final queue = await db.localSaleDao.pendingQueue();

    expect(queue.map((entry) => entry.transactionUuid), ['sale-a', 'sale-b']);
  });

  test('failed sales stay visible and manual retry resets the window', () async {
    await seedProduct(stock: 5);
    await db.localSaleDao.createSale(
      uuid: 'sale-failed',
      paymentMethod: 'CASH',
      clientCreatedAt: DateTime(2026, 12, 7, 10),
      reportedTotalCents: 650,
      totalCents: 650,
      globalDiscountCents: 0,
      lines: [line(quantity: 1)],
      now: DateTime(2026, 12, 7, 10),
    );

    await db.localSaleDao.markFailed('sale-failed', 'Stock central insuffisant.');

    expect(await db.localSaleDao.failedCount(), 1);
    final failed = await db.localSaleDao.failedTransactions();
    expect(failed.single.uuid, 'sale-failed');
    expect(failed.single.lastError, 'Stock central insuffisant.');

    await db.localSaleDao.retryFailed('sale-failed');

    final retried = await db.localSaleDao.transactionByUuid('sale-failed');
    expect(retried?.status, 'PENDING');
    expect(retried?.attemptCount, 0);
    expect(retried?.nextAttemptAt, isNull);
    expect(await db.localSaleDao.failedCount(), 0);
    expect(await db.localSaleDao.pendingCount(), 1);
  });

  test('catalogue search works by name and barcode', () async {
    await seedProduct();

    expect(await db.localCatalogueDao.search('eau'), hasLength(1));
    expect(await db.localCatalogueDao.search('400638'), hasLength(1));
    expect(await db.localCatalogueDao.search('absent'), isEmpty);
  });
}
