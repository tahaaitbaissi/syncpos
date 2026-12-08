import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/theme/app_theme.dart';
import 'package:syncpos_app/data/local/app_database.dart';
import 'package:syncpos_app/features/sync/presentation/sync_page.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final now = DateTime(2026, 12, 8, 10);
    await db.localCatalogueDao.upsertProducts([
      LocalProductsCompanion.insert(
        id: const Value(1),
        name: 'Produit test',
        barcode: '6111000000017',
        priceCents: 650,
        stockQuantity: const Value(5),
        updatedAt: now,
      ),
    ]);
    await db.localSaleDao.createSale(
      uuid: 'sale-failed',
      paymentMethod: 'CASH',
      clientCreatedAt: now,
      reportedTotalCents: 650,
      totalCents: 650,
      globalDiscountCents: 0,
      lines: const [
        LocalSaleLine(
          productId: 1,
          productName: 'Produit test',
          quantity: 1,
          unitPriceCents: 650,
          discountCents: 0,
          lineTotalCents: 650,
        ),
      ],
      now: now,
    );
    await db.localSaleDao.markFailed('sale-failed', 'Stock central insuffisant.');
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('shows a failed sale and retries it manually', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SyncPage(saleDao: db.localSaleDao, syncService: null),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('sale-failed'), findsOneWidget);
    expect(find.text('Stock central insuffisant.'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);

    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Aucune vente en échec'), findsOneWidget);
    expect((await db.localSaleDao.transactionByUuid('sale-failed'))?.status, 'PENDING');
  });
}
