import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Cached login identity for offline sessions.
class LocalUsers extends Table {
  IntColumn get id => integer()();
  TextColumn get username => text().unique()();
  TextColumn get fullName => text()();
  TextColumn get role => text()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached catalogue category.
class LocalCategories extends Table {
  IntColumn get id => integer()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached catalogue product with local stock.
class LocalProducts extends Table {
  IntColumn get id => integer()();
  IntColumn get categoryId => integer().nullable()();
  TextColumn get name => text()();
  TextColumn get barcode => text().unique()();
  IntColumn get priceCents => integer()();
  IntColumn get stockQuantity => integer().withDefault(const Constant(0))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A locally committed sale. `uuid` is the client idempotency key.
class LocalTransactions extends Table {
  TextColumn get uuid => text()();
  TextColumn get status => text().withDefault(const Constant('PENDING'))();
  TextColumn get paymentMethod => text()();
  DateTimeColumn get clientCreatedAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get totalCents => integer()();
  IntColumn get reportedTotalCents => integer()();
  IntColumn get globalDiscountCents =>
      integer().withDefault(const Constant(0))();
  DateTimeColumn get syncedAt => dateTime().nullable()();
  TextColumn get lastError => text().nullable()();
  IntColumn get attemptCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {uuid};
}

/// A line of a locally committed sale, with the price snapshot.
class LocalTransactionLines extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get transactionUuid =>
      text().references(LocalTransactions, #uuid)();
  IntColumn get productId => integer()();
  TextColumn get productName => text()();
  IntColumn get quantity => integer()();
  IntColumn get unitPriceCents => integer()();
  IntColumn get discountCents => integer().withDefault(const Constant(0))();
  IntColumn get lineTotalCents => integer()();
}

/// Local stock evidence.
class LocalStockMovements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId => integer()();
  TextColumn get movementType => text()();
  IntColumn get quantityDelta => integer()();
  TextColumn get referenceUuid =>
      text().nullable().references(LocalTransactions, #uuid)();
  TextColumn get reason => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

/// Pending-sync queue.
class SyncQueueEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get transactionUuid =>
      text().unique().references(LocalTransactions, #uuid)();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

/// Local append-only sale queue.
class LocalSaleLine {
  const LocalSaleLine({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPriceCents,
    required this.discountCents,
    required this.lineTotalCents,
  });

  final int productId;
  final String productName;
  final int quantity;
  final int unitPriceCents;
  final int discountCents;
  final int lineTotalCents;
}

/// Local sale validation/stock failure.
class LocalSaleException implements Exception {
  const LocalSaleException(this.message);

  final String message;

  @override
  String toString() => 'LocalSaleException($message)';
}

@DriftDatabase(
  tables: [
    LocalUsers,
    LocalCategories,
    LocalProducts,
    LocalTransactions,
    LocalTransactionLines,
    LocalStockMovements,
    SyncQueueEntries,
  ],
  daos: [LocalSaleDao, LocalCatalogueDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  AppDatabase.open()
    : super(
        driftDatabase(
          name: 'syncpos',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ),
      );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration =>
      MigrationStrategy(onCreate: (m) async => m.createAll());
}

@DriftAccessor(
  tables: [
    LocalProducts,
    LocalTransactions,
    LocalTransactionLines,
    LocalStockMovements,
    SyncQueueEntries,
  ],
)
class LocalSaleDao extends DatabaseAccessor<AppDatabase>
    with _$LocalSaleDaoMixin {
  LocalSaleDao(super.db);

  /// Commits a sale, its lines, local stock movements and sync-queue row atomically.
  Future<void> createSale({
    required String uuid,
    required String paymentMethod,
    required DateTime clientCreatedAt,
    required int reportedTotalCents,
    required int totalCents,
    required int globalDiscountCents,
    required List<LocalSaleLine> lines,
    DateTime? now,
  }) {
    return transaction(() async {
      if (lines.isEmpty) {
        throw const LocalSaleException(
          'A sale must contain at least one line.',
        );
      }
      if (totalCents < 0 || reportedTotalCents < 0 || globalDiscountCents < 0) {
        throw const LocalSaleException('Sale amounts must be non-negative.');
      }
      final saleTime = now ?? DateTime.now();
      final lineTotal = lines.fold<int>(
        0,
        (sum, line) => sum + line.lineTotalCents,
      );
      if (lineTotal - globalDiscountCents != totalCents) {
        throw const LocalSaleException('The local total is inconsistent.');
      }

      for (final line in lines) {
        if (line.quantity <= 0 ||
            line.unitPriceCents < 0 ||
            line.discountCents < 0 ||
            line.lineTotalCents < 0) {
          throw const LocalSaleException('A line contains invalid values.');
        }
        final product = await (select(
          localProducts,
        )..where((table) => table.id.equals(line.productId))).getSingleOrNull();
        if (product == null || !product.active) {
          throw LocalSaleException(
            'Product ${line.productId} is not available.',
          );
        }
        if (product.stockQuantity < line.quantity) {
          throw LocalSaleException(
            'Not enough local stock for ${product.name}.',
          );
        }
      }

      await into(localTransactions).insert(
        LocalTransactionsCompanion.insert(
          uuid: uuid,
          status: const Value('PENDING'),
          paymentMethod: paymentMethod,
          clientCreatedAt: clientCreatedAt,
          createdAt: saleTime,
          totalCents: totalCents,
          reportedTotalCents: reportedTotalCents,
          globalDiscountCents: Value(globalDiscountCents),
        ),
      );

      for (final line in lines) {
        await into(localTransactionLines).insert(
          LocalTransactionLinesCompanion.insert(
            transactionUuid: uuid,
            productId: line.productId,
            productName: line.productName,
            quantity: line.quantity,
            unitPriceCents: line.unitPriceCents,
            discountCents: Value(line.discountCents),
            lineTotalCents: line.lineTotalCents,
          ),
        );

        final product = await (select(
          localProducts,
        )..where((table) => table.id.equals(line.productId))).getSingle();
        await (update(
          localProducts,
        )..where((table) => table.id.equals(line.productId))).write(
          LocalProductsCompanion(
            stockQuantity: Value(product.stockQuantity - line.quantity),
            updatedAt: Value(saleTime),
          ),
        );

        await into(localStockMovements).insert(
          LocalStockMovementsCompanion.insert(
            productId: line.productId,
            movementType: 'SALE',
            quantityDelta: -line.quantity,
            referenceUuid: Value(uuid),
            createdAt: saleTime,
          ),
        );
      }

      await into(syncQueueEntries).insert(
        SyncQueueEntriesCompanion.insert(
          transactionUuid: uuid,
          createdAt: saleTime,
        ),
      );
    });
  }

  /// Returns pending queue entries oldest-first with a stable id tie-breaker.
  Future<List<SyncQueueEntry>> pendingQueue() {
    return (select(syncQueueEntries)..orderBy([
          (table) => OrderingTerm(expression: table.createdAt),
          (table) => OrderingTerm(expression: table.id),
        ]))
        .get();
  }

  /// Number of sales waiting for sync.
  Future<int> pendingCount() async {
    final count = localTransactions.uuid.count();
    final query = selectOnly(localTransactions)
      ..addColumns([count])
      ..where(localTransactions.status.equals('PENDING'));
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  /// Number of sales permanently rejected by the server.
  Future<int> failedCount() async {
    final count = localTransactions.uuid.count();
    final query = selectOnly(localTransactions)
      ..addColumns([count])
      ..where(localTransactions.status.equals('FAILED'));
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  /// Permanently failed sales, newest first, for manager/cashier review.
  Future<List<LocalTransaction>> failedTransactions() {
    return (select(localTransactions)
          ..where((table) => table.status.equals('FAILED'))
          ..orderBy([
            (table) => OrderingTerm(
              expression: table.clientCreatedAt,
              mode: OrderingMode.desc,
            ),
          ]))
        .get();
  }

  /// Recent locally committed sales, newest first.
  Future<List<LocalTransaction>> recentTransactions({int limit = 500}) {
    if (limit <= 0) {
      return Future.value(const <LocalTransaction>[]);
    }
    return (select(localTransactions)
          ..orderBy([
            (table) => OrderingTerm(
              expression: table.clientCreatedAt,
              mode: OrderingMode.desc,
            ),
            (table) => OrderingTerm(expression: table.uuid),
          ])
          ..limit(limit))
        .get();
  }

  /// Resets a failed sale to PENDING and clears its retry window.
  Future<void> retryFailed(String uuid) {
    return transaction(() async {
      await (update(
        localTransactions,
      )..where((table) => table.uuid.equals(uuid))).write(
        LocalTransactionsCompanion(
          status: const Value('PENDING'),
          attemptCount: const Value(0),
          nextAttemptAt: const Value(null),
        ),
      );
      await (update(
        syncQueueEntries,
      )..where((table) => table.transactionUuid.equals(uuid))).write(
        SyncQueueEntriesCompanion(
          attempts: const Value(0),
          nextAttemptAt: const Value(null),
        ),
      );
    });
  }

  /// Cancels a failed local sale, restores local stock and removes its queue row.
  Future<void> cancelFailed(String uuid, DateTime now) {
    return transaction(() async {
      final lines = await linesFor(uuid);
      for (final line in lines) {
        final product = await (select(
          localProducts,
        )..where((table) => table.id.equals(line.productId))).getSingleOrNull();
        if (product == null) {
          continue;
        }
        await (update(
          localProducts,
        )..where((table) => table.id.equals(line.productId))).write(
          LocalProductsCompanion(
            stockQuantity: Value(product.stockQuantity + line.quantity),
            updatedAt: Value(now),
          ),
        );
        await into(localStockMovements).insert(
          LocalStockMovementsCompanion.insert(
            productId: line.productId,
            movementType: 'CANCELLATION',
            quantityDelta: line.quantity,
            referenceUuid: Value(uuid),
            reason: const Value('Annulation d’une vente en échec'),
            createdAt: now,
          ),
        );
      }
      await (update(
        localTransactions,
      )..where((table) => table.uuid.equals(uuid))).write(
        LocalTransactionsCompanion(
          status: const Value('CANCELLED'),
          lastError: const Value(null),
          nextAttemptAt: const Value(null),
        ),
      );
      await (delete(
        syncQueueEntries,
      )..where((table) => table.transactionUuid.equals(uuid))).go();
    });
  }

  /// PENDING sales whose retry window is due, oldest first.
  Future<List<LocalTransaction>> pendingTransactions({
    int limit = 100,
    DateTime? now,
  }) async {
    final due = now ?? DateTime.now();
    final queue =
        await (select(syncQueueEntries)
              ..where(
                (entry) =>
                    entry.nextAttemptAt.isNull() |
                    entry.nextAttemptAt.isSmallerOrEqualValue(due),
              )
              ..orderBy([
                (table) => OrderingTerm(expression: table.createdAt),
                (table) => OrderingTerm(expression: table.id),
              ])
              ..limit(limit))
            .get();
    if (queue.isEmpty) {
      return const [];
    }
    final uuids = queue.map((entry) => entry.transactionUuid).toList();
    final transactions =
        await (select(localTransactions)..where(
              (table) =>
                  table.uuid.isIn(uuids) & table.status.equals('PENDING'),
            ))
            .get();
    final byUuid = {
      for (final transaction in transactions) transaction.uuid: transaction,
    };
    return [
      for (final entry in queue)
        if (byUuid[entry.transactionUuid] != null)
          byUuid[entry.transactionUuid]!,
    ];
  }

  /// Marks an accepted or duplicate sale as synced and removes it from the queue.
  Future<void> markSynced(String uuid, DateTime now) {
    return transaction(() async {
      await (update(
        localTransactions,
      )..where((table) => table.uuid.equals(uuid))).write(
        LocalTransactionsCompanion(
          status: const Value('SYNCED'),
          syncedAt: Value(now),
          lastError: const Value(null),
          nextAttemptAt: const Value(null),
        ),
      );
      await (delete(
        syncQueueEntries,
      )..where((table) => table.transactionUuid.equals(uuid))).go();
    });
  }

  /// Marks a permanent rejection. The queue row stays for manager review.
  Future<void> markFailed(String uuid, String message) {
    return transaction(() async {
      final current = await transactionByUuid(uuid);
      final attempts = (current?.attemptCount ?? 0) + 1;
      await (update(
        localTransactions,
      )..where((table) => table.uuid.equals(uuid))).write(
        LocalTransactionsCompanion(
          status: const Value('FAILED'),
          lastError: Value(message),
          attemptCount: Value(attempts),
          nextAttemptAt: const Value(null),
        ),
      );
      await (update(
        syncQueueEntries,
      )..where((table) => table.transactionUuid.equals(uuid))).write(
        SyncQueueEntriesCompanion(
          attempts: Value(attempts),
          lastError: Value(message),
          nextAttemptAt: const Value(null),
        ),
      );
    });
  }

  /// Keeps a retryable sale PENDING and schedules the next attempt.
  Future<void> markRetry(
    String uuid,
    String message,
    DateTime nextAttemptAt,
    DateTime now,
  ) {
    return transaction(() async {
      final current = await transactionByUuid(uuid);
      final attempts = (current?.attemptCount ?? 0) + 1;
      await (update(
        localTransactions,
      )..where((table) => table.uuid.equals(uuid))).write(
        LocalTransactionsCompanion(
          status: const Value('PENDING'),
          lastError: Value(message),
          attemptCount: Value(attempts),
          nextAttemptAt: Value(nextAttemptAt),
        ),
      );
      await (update(
        syncQueueEntries,
      )..where((table) => table.transactionUuid.equals(uuid))).write(
        SyncQueueEntriesCompanion(
          attempts: Value(attempts),
          lastError: Value(message),
          nextAttemptAt: Value(nextAttemptAt),
        ),
      );
    });
  }

  Future<LocalTransaction?> transactionByUuid(String uuid) {
    return (select(
      localTransactions,
    )..where((table) => table.uuid.equals(uuid))).getSingleOrNull();
  }

  Future<List<LocalTransactionLine>> linesFor(String uuid) {
    return (select(
      localTransactionLines,
    )..where((table) => table.transactionUuid.equals(uuid))).get();
  }
}

@DriftAccessor(tables: [LocalCategories, LocalProducts])
class LocalCatalogueDao extends DatabaseAccessor<AppDatabase>
    with _$LocalCatalogueDaoMixin {
  LocalCatalogueDao(super.db);

  Future<void> upsertCategories(List<LocalCategoriesCompanion> rows) {
    return batch((batch) {
      batch.insertAll(localCategories, rows, mode: InsertMode.insertOrReplace);
    });
  }

  Future<void> upsertProducts(List<LocalProductsCompanion> rows) {
    return batch((batch) {
      batch.insertAll(localProducts, rows, mode: InsertMode.insertOrReplace);
    });
  }

  Future<List<LocalCategory>> activeCategories() {
    return (select(localCategories)
          ..where((table) => table.active.equals(true))
          ..orderBy([(table) => OrderingTerm(expression: table.name)]))
        .get();
  }

  Future<List<LocalProduct>> activeProducts() {
    return (select(localProducts)
          ..where((table) => table.active.equals(true))
          ..orderBy([(table) => OrderingTerm(expression: table.name)]))
        .get();
  }

  Future<List<LocalProduct>> search(String query) async {
    final products = await activeProducts();
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) {
      return products;
    }
    return products
        .where(
          (product) =>
              product.name.toLowerCase().contains(needle) ||
              product.barcode.contains(needle),
        )
        .toList();
  }

  Future<void> deactivateProduct(int id, DateTime now) {
    return (update(localProducts)..where((table) => table.id.equals(id))).write(
      LocalProductsCompanion(active: const Value(false), updatedAt: Value(now)),
    );
  }
}
