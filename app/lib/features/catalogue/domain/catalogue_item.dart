/// Category exposed to feature code by the catalogue repository.
class CatalogueCategory {
  const CatalogueCategory({required this.id, required this.name});

  final int id;
  final String name;
}

/// Product snapshot exposed to feature code by the catalogue repository.
class CatalogueItem {
  const CatalogueItem({
    required this.id,
    required this.categoryId,
    required this.name,
    required this.barcode,
    required this.priceCents,
    required this.stockQuantity,
    required this.active,
  });

  final int id;
  final int? categoryId;
  final String name;
  final String barcode;
  final int priceCents;
  final int stockQuantity;
  final bool active;
}
