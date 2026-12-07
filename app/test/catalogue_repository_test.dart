import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/data/local/app_database.dart';
import 'package:syncpos_app/features/catalogue/data/catalogue_remote.dart';
import 'package:syncpos_app/features/catalogue/data/catalogue_repository.dart';

void main() {
  late AppDatabase db;
  late FakeCatalogueRemote remote;
  late CatalogueRepository repository;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeCatalogueRemote(
      categories: [
        const RemoteCategory(
          id: 1,
          name: 'Boissons',
          description: 'Fraîches',
          active: true,
        ),
      ],
      products: [
        _product(id: 1, name: 'Eau minérale', barcode: '4006381333931', price: 650),
        _product(id: 2, name: 'Jus', barcode: '5901234123457', price: 1200),
      ],
    );
    repository = CatalogueRepository(
      local: db.localCatalogueDao,
      remote: remote,
      now: () => DateTime(2026, 12, 7, 10),
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('full refresh caches the catalogue and supports search', () async {
    await repository.refresh(full: true);

    expect(await repository.activeProducts(), hasLength(2));
    expect(await repository.search('eau'), hasLength(1));
    expect(await repository.search('400638'), hasLength(1));
    expect(remote.lastUpdatedSince, isNull);
  });

  test('delta refresh sends updated_since and upserts without duplicates', () async {
    await repository.refresh(full: true);
    remote.products = [
      _product(id: 1, name: 'Eau minérale 1.5L', barcode: '4006381333931', price: 700),
      _product(id: 2, name: 'Jus', barcode: '5901234123457', price: 1200),
    ];

    await repository.refresh();

    expect(remote.lastUpdatedSince, DateTime(2026, 12, 7, 10));
    final products = await repository.activeProducts();
    expect(products, hasLength(2));
    expect(products.firstWhere((product) => product.id == 1).priceCents, 700);
  });

  test('full refresh deactivates products removed from the server', () async {
    await repository.refresh(full: true);
    remote.products = [
      _product(id: 1, name: 'Eau minérale', barcode: '4006381333931', price: 650),
    ];

    await repository.refresh(full: true);

    expect(await repository.activeProducts(), hasLength(1));
    expect(await repository.search('Jus'), isEmpty);
  });
}

RemoteProduct _product({
  required int id,
  required String name,
  required String barcode,
  required int price,
}) {
  return RemoteProduct(
    id: id,
    categoryId: 1,
    name: name,
    barcode: barcode,
    priceCents: price,
    stockQuantity: 10,
    active: true,
    updatedAt: DateTime(2026, 12, 7, 9),
  );
}

class FakeCatalogueRemote implements CatalogueRemote {
  FakeCatalogueRemote({required this.categories, required this.products});

  List<RemoteCategory> categories;
  List<RemoteProduct> products;
  DateTime? lastUpdatedSince;

  @override
  Future<List<RemoteCategory>> fetchCategories() async => categories;

  @override
  Future<List<RemoteProduct>> fetchProducts({DateTime? updatedSince}) async {
    lastUpdatedSince = updatedSince;
    return products;
  }
}
