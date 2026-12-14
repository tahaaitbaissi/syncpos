import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:syncpos_app/core/theme/app_theme.dart';
import 'package:syncpos_app/features/manager/data/manager_repository.dart';
import 'package:syncpos_app/features/manager/presentation/manager_catalogue_page.dart';
import 'package:syncpos_app/features/manager/presentation/manager_stock_page.dart';

class _FakeManagerRepository implements ManagerRepository {
  _FakeManagerRepository()
    : categories = const [
        ManagerCategory(
          id: 1,
          name: 'Boissons',
          description: 'Fraîches',
          active: true,
        ),
      ],
      products = const [
        ManagerProduct(
          id: 1,
          categoryId: 1,
          name: 'Eau minérale',
          barcode: '6111000000017',
          priceCents: 650,
          stockQuantity: 5,
          active: true,
        ),
      ];

  final List<ManagerCategory> categories;
  final List<ManagerProduct> products;
  final adjustments = <(int, int, String)>[];

  @override
  Future<List<ManagerCategory>> fetchCategories() async => categories;

  @override
  Future<List<ManagerProduct>> fetchProducts({String? query}) async => products;

  @override
  Future<void> createCategory(String name, String? description) async {}

  @override
  Future<void> updateCategory(int id, String name, String? description) async {}

  @override
  Future<void> deactivateCategory(int id) async {}

  @override
  Future<void> createProduct({
    required int categoryId,
    required String name,
    required String barcode,
    required int priceCents,
    required int stockQuantity,
  }) async {}

  @override
  Future<void> updateProduct({
    required int id,
    required int categoryId,
    required String name,
    required String barcode,
    required int priceCents,
  }) async {}

  @override
  Future<void> deactivateProduct(int id) async {}

  @override
  Future<int> adjustStock(int productId, int delta, String reason) async {
    adjustments.add((productId, delta, reason));
    return 4;
  }

  @override
  Future<List<ManagerStockMovement>> fetchMovements(int productId) async =>
      const [];
}

void main() {
  testWidgets('manager catalogue lists categories and products', (
    tester,
  ) async {
    final repository = _FakeManagerRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ManagerCataloguePage(repository: repository),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Boissons'), findsOneWidget);
    expect(find.text('Eau minérale'), findsOneWidget);
    expect(find.text('6,50 MAD'), findsOneWidget);
    expect(find.text('Nouveau produit'), findsOneWidget);
  });

  testWidgets('manager stock adjusts with a reason', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _FakeManagerRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ManagerStockPage(repository: repository),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ajuster'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '-1');
    await tester.enterText(find.byType(TextField).at(1), 'Casse');
    await tester.tap(find.text('Appliquer'));
    await tester.pumpAndSettle();

    expect(repository.adjustments, hasLength(1));
    expect(repository.adjustments.single.$1, 1);
    expect(repository.adjustments.single.$2, -1);
    expect(repository.adjustments.single.$3, 'Casse');
  });

  testWidgets('manager catalogue shows the product QR label', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ManagerCataloguePage(repository: _FakeManagerRepository()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Afficher le QR code'));
    await tester.pumpAndSettle();

    expect(find.text('Étiquette QR'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is QrPainter,
      ),
      findsOneWidget,
    );
    expect(find.text('6111000000017'), findsWidgets);
  });
}
