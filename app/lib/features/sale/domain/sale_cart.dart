import 'dart:math';

/// Product data needed by the sale flow.
class SaleItem {
  const SaleItem({
    required this.productId,
    required this.name,
    required this.barcode,
    required this.unitPriceCents,
    required this.stockQuantity,
    required this.active,
    this.categoryId,
  });

  final int productId;
  final String name;
  final String barcode;
  final int unitPriceCents;
  final int stockQuantity;
  final bool active;
  final int? categoryId;

  SaleItem copyWith({int? stockQuantity}) {
    return SaleItem(
      productId: productId,
      name: name,
      barcode: barcode,
      unitPriceCents: unitPriceCents,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      active: active,
      categoryId: categoryId,
    );
  }
}

/// One cart line. Discounts are stored in centimes.
class CartLine {
  const CartLine({
    required this.item,
    required this.quantity,
    this.discountCents = 0,
  });

  final SaleItem item;
  final int quantity;
  final int discountCents;

  int get grossCents => item.unitPriceCents * quantity;

  int get lineTotalCents => max(0, grossCents - discountCents);

  CartLine copyWith({int? quantity, int? discountCents}) {
    return CartLine(
      item: item,
      quantity: quantity ?? this.quantity,
      discountCents: discountCents ?? this.discountCents,
    );
  }
}

/// Immutable cart with server-independent totals.
class SaleCart {
  const SaleCart({this.lines = const [], this.globalDiscountCents = 0});

  final List<CartLine> lines;
  final int globalDiscountCents;

  static const empty = SaleCart();

  int get itemCount => lines.fold(0, (sum, line) => sum + line.quantity);

  int get subtotalCents =>
      lines.fold(0, (sum, line) => sum + line.grossCents);

  int get lineDiscountCents =>
      lines.fold(0, (sum, line) => sum + line.discountCents);

  int get discountCents => lineDiscountCents + globalDiscountCents;

  int get totalCents => max(0, subtotalCents - discountCents);

  bool get isEmpty => lines.isEmpty;

  CartLine? lineFor(int productId) {
    for (final line in lines) {
      if (line.item.productId == productId) {
        return line;
      }
    }
    return null;
  }

  SaleCart add(SaleItem item) {
    if (!item.active || item.stockQuantity <= 0) {
      return this;
    }
    final existing = lineFor(item.productId);
    if (existing == null) {
      return SaleCart(
        lines: [...lines, CartLine(item: item, quantity: 1)],
        globalDiscountCents: globalDiscountCents,
      );
    }
    if (existing.quantity >= item.stockQuantity) {
      return this;
    }
    return SaleCart(
      lines: lines
          .map((line) => line.item.productId == item.productId
              ? line.copyWith(quantity: line.quantity + 1)
              : line)
          .toList(),
      globalDiscountCents: globalDiscountCents,
    );
  }

  SaleCart decrement(int productId) {
    final existing = lineFor(productId);
    if (existing == null) {
      return this;
    }
    if (existing.quantity <= 1) {
      return remove(productId);
    }
    return SaleCart(
      lines: lines
          .map((line) => line.item.productId == productId
              ? line.copyWith(quantity: line.quantity - 1)
              : line)
          .toList(),
      globalDiscountCents: globalDiscountCents,
    );
  }

  SaleCart remove(int productId) {
    return SaleCart(
      lines: lines.where((line) => line.item.productId != productId).toList(),
      globalDiscountCents: globalDiscountCents,
    );
  }

  SaleCart clear() => SaleCart.empty;

  SaleCart setLineDiscount(int productId, int cents) {
    final existing = lineFor(productId);
    if (existing == null) {
      return this;
    }
    final safeCents = cents.clamp(0, existing.grossCents).toInt();
    return SaleCart(
      lines: lines
          .map((line) => line.item.productId == productId
              ? line.copyWith(discountCents: safeCents)
              : line)
          .toList(),
      globalDiscountCents: globalDiscountCents,
    );
  }

  SaleCart setGlobalDiscount(int cents) {
    final maxDiscount = max(0, subtotalCents - lineDiscountCents);
    return SaleCart(
      lines: lines,
      globalDiscountCents: cents.clamp(0, maxDiscount).toInt(),
    );
  }
}
