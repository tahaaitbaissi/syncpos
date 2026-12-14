import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:syncpos_app/core/theme/app_theme.dart';
import 'package:syncpos_app/data/local/app_database.dart';
import 'package:syncpos_app/features/auth/domain/session_user.dart';
import 'package:syncpos_app/features/catalogue/data/catalogue_remote.dart';
import 'package:syncpos_app/features/sale/presentation/sale_page.dart';

class _FakeCatalogue implements CatalogueRemote {
  @override
  Future<List<RemoteCategory>> fetchCategories() async {
    return const [
      RemoteCategory(id: 1, name: 'Boissons', description: null, active: true),
    ];
  }

  @override
  Future<List<RemoteProduct>> fetchProducts({DateTime? updatedSince}) async {
    return [
      RemoteProduct(
        id: 1,
        categoryId: 1,
        name: 'Eau minérale 1,5 L',
        barcode: '6111000000017',
        priceCents: 600,
        stockQuantity: 3,
        active: true,
        updatedAt: DateTime(2026),
      ),
      RemoteProduct(
        id: 2,
        categoryId: 1,
        name: 'Café moulu 250 g',
        barcode: '6111000000024',
        priceCents: 2450,
        stockQuantity: 10,
        active: true,
        updatedAt: DateTime(2026),
      ),
    ];
  }
}

const _cashier = SessionUser(
  id: 2,
  username: 'cashier',
  fullName: 'Karim Bennani',
  role: 'ROLE_CASHIER',
  active: true,
);

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final now = DateTime(2026);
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
        name: 'Eau minérale 1,5 L',
        barcode: '6111000000017',
        priceCents: 600,
        stockQuantity: const Value(3),
        updatedAt: now,
      ),
      LocalProductsCompanion.insert(
        id: const Value(2),
        categoryId: const Value(1),
        name: 'Café moulu 250 g',
        barcode: '6111000000024',
        priceCents: 2450,
        stockQuantity: const Value(10),
        updatedAt: now,
      ),
    ]);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('sale page fits the mobile register layout', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SalePage(
          user: _cashier,
          onLogout: () async {},
          catalogue: _FakeCatalogue(),
          saleDao: db.localSaleDao,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Eau minérale 1,5 L'), findsOneWidget);
    expect(find.text('Panier'), findsOneWidget);

    await tester.tap(find.text('Eau minérale 1,5 L'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir le panier'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Valider le paiement'), findsOneWidget);
  });

  testWidgets('sale page commits the sale and previews a receipt', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SalePage(
          user: _cashier,
          onLogout: () async {},
          catalogue: _FakeCatalogue(),
          saleDao: db.localSaleDao,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Eau minérale 1,5 L'), findsOneWidget);
    expect(find.text('Panier'), findsOneWidget);

    await tester.tap(find.text('Eau minérale 1,5 L'));
    await tester.pumpAndSettle();

    expect(find.text('6,00 MAD'), findsWidgets);
    expect(find.text('Valider le paiement'), findsOneWidget);

    await tester.tap(find.text('Valider le paiement'));
    await tester.pumpAndSettle();

    expect(find.text('Paiement'), findsOneWidget);
    expect(find.text('Confirmer le paiement'), findsOneWidget);

    await tester.tap(find.text('Confirmer le paiement'));
    await tester.pumpAndSettle();

    expect(find.text('Reçu de vente'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is QrPainter,
      ),
      findsOneWidget,
    );
    expect(find.text('Scannez pour retrouver ce reçu'), findsOneWidget);
    expect(
      find.text('Enregistrée localement · en attente de synchronisation'),
      findsOneWidget,
    );
    expect(find.text('Nouvelle vente'), findsOneWidget);

    await tester.tap(find.text('Nouvelle vente'));
    await tester.pumpAndSettle();

    expect(find.text('Panier vide'), findsOneWidget);

    final queue = await db.localSaleDao.pendingQueue();
    expect(queue, hasLength(1));
    final transaction = await db.localSaleDao.transactionByUuid(
      queue.single.transactionUuid,
    );
    expect(transaction?.status, 'PENDING');
    expect(transaction?.paymentMethod, 'CASH');
    final product = await (db.select(
      db.localProducts,
    )..where((table) => table.id.equals(1))).getSingle();
    expect(product.stockQuantity, 2);
  });

  testWidgets('insufficient local stock blocks the receipt', (tester) async {
    await (db.update(db.localProducts)..where((table) => table.id.equals(1)))
        .write(const LocalProductsCompanion(stockQuantity: Value(1)));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SalePage(
          user: _cashier,
          onLogout: () async {},
          catalogue: _FakeCatalogue(),
          saleDao: db.localSaleDao,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Eau minérale 1,5 L').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eau minérale 1,5 L').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Valider le paiement'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer le paiement'));
    await tester.pumpAndSettle();

    expect(find.text('Reçu de vente'), findsNothing);
    expect(
      find.text(
        'La vente n’a pas pu être enregistrée. Vérifiez le stock local.',
      ),
      findsOneWidget,
    );
    expect(await db.localSaleDao.pendingQueue(), isEmpty);
    final product = await (db.select(
      db.localProducts,
    )..where((table) => table.id.equals(1))).getSingle();
    expect(product.stockQuantity, 1);
  });
}
