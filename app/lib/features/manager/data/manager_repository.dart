import '../../../core/api/api_client.dart';

class ManagerCategory {
  const ManagerCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.active,
  });

  final int id;
  final String name;
  final String? description;
  final bool active;

  static ManagerCategory fromJson(Map<String, dynamic> json) {
    return ManagerCategory(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      description: json['description'] as String?,
      active: json['active'] as bool? ?? true,
    );
  }
}

class ManagerProduct {
  const ManagerProduct({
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

  static ManagerProduct fromJson(Map<String, dynamic> json) {
    return ManagerProduct(
      id: (json['id'] as num).toInt(),
      categoryId: (json['category_id'] as num?)?.toInt(),
      name: json['name'] as String,
      barcode: json['barcode'] as String,
      priceCents: ((json['price'] as num) * 100).round(),
      stockQuantity: (json['stock_quantity'] as num).toInt(),
      active: json['active'] as bool? ?? true,
    );
  }
}

class ManagerStockMovement {
  const ManagerStockMovement({
    required this.id,
    required this.movementType,
    required this.quantityDelta,
    required this.reason,
    required this.referenceUuid,
    required this.createdAt,
  });

  final int id;
  final String movementType;
  final int quantityDelta;
  final String? reason;
  final String? referenceUuid;
  final DateTime createdAt;

  static ManagerStockMovement fromJson(Map<String, dynamic> json) {
    return ManagerStockMovement(
      id: (json['id'] as num).toInt(),
      movementType: json['movement_type'] as String,
      quantityDelta: (json['quantity_delta'] as num).toInt(),
      reason: json['reason'] as String?,
      referenceUuid: json['reference_uuid'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

/// Manager catalogue and stock operations.
abstract class ManagerRepository {
  Future<List<ManagerCategory>> fetchCategories();

  Future<void> createCategory(String name, String? description);

  Future<void> updateCategory(int id, String name, String? description);

  Future<void> deactivateCategory(int id);

  Future<List<ManagerProduct>> fetchProducts({String? query});

  Future<void> createProduct({
    required int categoryId,
    required String name,
    required String barcode,
    required int priceCents,
    required int stockQuantity,
  });

  Future<void> updateProduct({
    required int id,
    required int categoryId,
    required String name,
    required String barcode,
    required int priceCents,
  });

  Future<void> deactivateProduct(int id);

  Future<int> adjustStock(int productId, int delta, String reason);

  Future<List<ManagerStockMovement>> fetchMovements(int productId);
}

/// HTTP implementation of the manager repository.
class HttpManagerRepository implements ManagerRepository {
  const HttpManagerRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<ManagerCategory>> fetchCategories() async {
    final body = await _client.get(
      '/api/v1/categories',
      query: {'size': '100', 'include_inactive': 'true'},
    );
    final items = (body as Map)['items'] as List;
    return items
        .map((item) => ManagerCategory.fromJson((item as Map).cast<String, dynamic>()))
        .toList();
  }

  @override
  Future<void> createCategory(String name, String? description) {
    return _client.post(
      '/api/v1/categories',
      body: {'name': name, 'description': description},
    );
  }

  @override
  Future<void> updateCategory(int id, String name, String? description) {
    return _client.put(
      '/api/v1/categories/$id',
      body: {'name': name, 'description': description},
    );
  }

  @override
  Future<void> deactivateCategory(int id) {
    return _client.delete('/api/v1/categories/$id');
  }

  @override
  Future<List<ManagerProduct>> fetchProducts({String? query}) async {
    final body = await _client.get(
      '/api/v1/products',
      query: {
        'size': '100',
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      },
    );
    final items = (body as Map)['items'] as List;
    return items
        .map((item) => ManagerProduct.fromJson((item as Map).cast<String, dynamic>()))
        .toList();
  }

  @override
  Future<void> createProduct({
    required int categoryId,
    required String name,
    required String barcode,
    required int priceCents,
    required int stockQuantity,
  }) {
    return _client.post(
      '/api/v1/products',
      body: {
        'category_id': categoryId,
        'name': name,
        'barcode': barcode,
        'price': _amount(priceCents),
        'stock_quantity': stockQuantity,
      },
    );
  }

  @override
  Future<void> updateProduct({
    required int id,
    required int categoryId,
    required String name,
    required String barcode,
    required int priceCents,
  }) {
    return _client.put(
      '/api/v1/products/$id',
      body: {
        'category_id': categoryId,
        'name': name,
        'barcode': barcode,
        'price': _amount(priceCents),
      },
    );
  }

  @override
  Future<void> deactivateProduct(int id) {
    return _client.delete('/api/v1/products/$id');
  }

  @override
  Future<int> adjustStock(int productId, int delta, String reason) async {
    final body = await _client.post(
      '/api/v1/products/$productId/stock-adjustments',
      body: {'delta': delta, 'reason': reason},
    );
    return ((body as Map)['stock_quantity'] as num).toInt();
  }

  @override
  Future<List<ManagerStockMovement>> fetchMovements(int productId) async {
    final body = await _client.get(
      '/api/v1/products/$productId/stock-movements',
      query: {'size': '100'},
    );
    final items = (body as Map)['items'] as List;
    return items
        .map((item) => ManagerStockMovement.fromJson(
              (item as Map).cast<String, dynamic>(),
            ))
        .toList();
  }
}

String _amount(int cents) {
  final whole = cents ~/ 100;
  final fraction = (cents % 100).toString().padLeft(2, '0');
  return '$whole.$fraction';
}
