import '../../../core/api/api_client.dart';

/// Category returned by the backend catalogue.
class RemoteCategory {
  const RemoteCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.active,
  });

  final int id;
  final String name;
  final String? description;
  final bool active;

  static RemoteCategory fromJson(Map<String, dynamic> json) {
    return RemoteCategory(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      description: json['description'] as String?,
      active: json['active'] as bool? ?? true,
    );
  }
}

/// Product returned by the backend catalogue.
class RemoteProduct {
  const RemoteProduct({
    required this.id,
    required this.categoryId,
    required this.name,
    required this.barcode,
    required this.priceCents,
    required this.stockQuantity,
    required this.active,
    required this.updatedAt,
  });

  final int id;
  final int? categoryId;
  final String name;
  final String barcode;
  final int priceCents;
  final int stockQuantity;
  final bool active;
  final DateTime updatedAt;

  static RemoteProduct fromJson(Map<String, dynamic> json) {
    final rawPrice = json['price'] as num;
    final rawDate = json['updated_at'] as String?;
    return RemoteProduct(
      id: (json['id'] as num).toInt(),
      categoryId: (json['category_id'] as num?)?.toInt(),
      name: json['name'] as String,
      barcode: json['barcode'] as String,
      priceCents: (rawPrice * 100).round(),
      stockQuantity: (json['stock_quantity'] as num).toInt(),
      active: json['active'] as bool? ?? true,
      updatedAt: rawDate == null ? DateTime.now() : DateTime.parse(rawDate),
    );
  }
}

/// Catalogue source used by [CatalogueRepository].
abstract class CatalogueRemote {
  Future<List<RemoteCategory>> fetchCategories();

  Future<List<RemoteProduct>> fetchProducts({DateTime? updatedSince});
}

/// HTTP catalogue source.
class HttpCatalogueRemote implements CatalogueRemote {
  const HttpCatalogueRemote(this._client);

  final ApiClient _client;

  @override
  Future<List<RemoteCategory>> fetchCategories() async {
    final body = await _client.get(
      '/api/v1/categories',
      query: {'size': '100'},
    );
    final items = (body as Map)['items'] as List;
    return items
        .map((item) => RemoteCategory.fromJson((item as Map).cast<String, dynamic>()))
        .toList();
  }

  @override
  Future<List<RemoteProduct>> fetchProducts({DateTime? updatedSince}) async {
    final query = <String, String>{'size': '100'};
    if (updatedSince != null) {
      query['updated_since'] = updatedSince.toUtc().toIso8601String();
    }
    final body = await _client.get('/api/v1/products', query: query);
    final items = (body as Map)['items'] as List;
    return items
        .map((item) => RemoteProduct.fromJson((item as Map).cast<String, dynamic>()))
        .toList();
  }
}
