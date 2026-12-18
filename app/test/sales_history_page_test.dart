import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/components/ui/qr_code.dart';
import 'package:syncpos_app/core/theme/app_theme.dart';
import 'package:syncpos_app/data/local/app_database.dart';
import 'package:syncpos_app/features/cashier/presentation/sales_history_page.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> seedSale() async {
    final createdAt = DateTime(2026, 12, 12, 10);
    await database.localCatalogueDao.upsertProducts([
      LocalProductsCompanion.insert(
        id: const Value(1),
        name: 'Café',
        barcode: '1234567890123',
        priceCents: 2500,
        stockQuantity: const Value(4),
        updatedAt: createdAt,
      ),
    ]);
    await database.localSaleDao.createSale(
      uuid: '12345678-1234-1234-1234-123456789abc',
      paymentMethod: 'CASH',
      clientCreatedAt: createdAt,
      reportedTotalCents: 5000,
      totalCents: 5000,
      globalDiscountCents: 0,
      lines: const [
        LocalSaleLine(
          productId: 1,
          productName: 'Café',
          quantity: 2,
          unitPriceCents: 2500,
          discountCents: 0,
          lineTotalCents: 5000,
        ),
      ],
      now: createdAt,
    );
  }

  testWidgets('shows local sales and opens a detailed QR receipt', (
    tester,
  ) async {
    await seedSale();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SalesHistoryPage(saleDao: database.localSaleDao)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Historique des ventes'), findsOneWidget);
    expect(find.text('Vente 12345678'), findsOneWidget);
    expect(find.text('50,00 MAD'), findsOneWidget);

    await tester.tap(find.text('Vente 12345678'));
    await tester.pumpAndSettle();

    expect(find.text('Reçu de vente'), findsOneWidget);
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('2 × 25,00 MAD'), findsOneWidget);
    expect(find.byType(SyncPosQrCode), findsOneWidget);
  });

  testWidgets('filters local sales by status and payment method', (
    tester,
  ) async {
    await seedSale();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SalesHistoryPage(saleDao: database.localSaleDao)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Synchronisées'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun résultat'), findsOneWidget);

    await tester.tap(find.text('Toutes'));
    await tester.enterText(find.byType(TextField), 'espèces');
    await tester.pumpAndSettle();
    expect(find.text('Vente 12345678'), findsOneWidget);
  });
}
