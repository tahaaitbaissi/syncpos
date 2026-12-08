import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/theme/app_theme.dart';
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

  testWidgets('sale page adds a product and previews a receipt', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SalePage(
          user: _cashier,
          onLogout: () async {},
          catalogue: _FakeCatalogue(),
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
    expect(find.text('Aperçu du reçu'), findsOneWidget);
    expect(find.text('Nouvelle vente'), findsOneWidget);

    await tester.tap(find.text('Nouvelle vente'));
    await tester.pumpAndSettle();

    expect(find.text('Panier vide'), findsOneWidget);
  });
}
