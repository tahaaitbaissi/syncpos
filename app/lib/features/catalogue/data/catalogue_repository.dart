// ignore_for_file: prefer_initializing_formals

import 'package:drift/drift.dart';

import '../../../data/local/app_database.dart';
import '../domain/catalogue_item.dart';
import 'catalogue_remote.dart';

/// Refreshes and searches the local catalogue cache.
class CatalogueRepository {
  CatalogueRepository({
    required LocalCatalogueDao local,
    required CatalogueRemote remote,
    DateTime Function()? now,
  })  : _local = local,
        _remote = remote,
        _now = now ?? DateTime.now;

  final LocalCatalogueDao _local;
  final CatalogueRemote _remote;
  final DateTime Function() _now;

  DateTime? _lastSyncedAt;

  /// Refreshes categories and products. A full refresh also deactivates products that disappeared
  /// from the server's active catalogue.
  Future<void> refresh({bool full = false}) async {
    final now = _now();
    final categories = await _remote.fetchCategories();
    await _local.upsertCategories(
      categories.map((category) {
        return LocalCategoriesCompanion.insert(
          id: Value(category.id),
          name: category.name,
          description: Value(category.description),
          active: Value(category.active),
          updatedAt: now,
        );
      }).toList(),
    );

    final effectiveFull = full || _lastSyncedAt == null;
    final products = await _remote.fetchProducts(
      updatedSince: effectiveFull ? null : _lastSyncedAt,
    );
    await _local.upsertProducts(
      products.map((product) {
        return LocalProductsCompanion.insert(
          id: Value(product.id),
          categoryId: Value(product.categoryId),
          name: product.name,
          barcode: product.barcode,
          priceCents: product.priceCents,
          stockQuantity: Value(product.stockQuantity),
          active: Value(product.active),
          updatedAt: product.updatedAt,
        );
      }).toList(),
    );

    if (effectiveFull) {
      final remoteIds = products.map((product) => product.id).toSet();
      final localProducts = await _local.activeProducts();
      for (final local in localProducts) {
        if (!remoteIds.contains(local.id)) {
          await _local.deactivateProduct(local.id, now);
        }
      }
    }
    _lastSyncedAt = now;
  }

  Future<List<LocalProduct>> search(String query) => _local.search(query);

  Future<List<LocalProduct>> activeProducts() => _local.activeProducts();

  Future<List<CatalogueCategory>> activeCategories() async {
    final rows = await _local.activeCategories();
    return rows
        .map((row) => CatalogueCategory(id: row.id, name: row.name))
        .toList();
  }

  Future<List<CatalogueItem>> activeItems() async {
    final rows = await _local.activeProducts();
    return rows
        .map(
          (row) => CatalogueItem(
            id: row.id,
            categoryId: row.categoryId,
            name: row.name,
            barcode: row.barcode,
            priceCents: row.priceCents,
            stockQuantity: row.stockQuantity,
            active: row.active,
          ),
        )
        .toList();
  }
}
