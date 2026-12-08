import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/utils/money_format.dart';
import 'package:syncpos_app/core/utils/uuid.dart';
import 'package:syncpos_app/features/sale/domain/sale_cart.dart';

const _water = SaleItem(
  productId: 1,
  name: 'Eau minérale 1,5 L',
  barcode: '6111000000017',
  unitPriceCents: 600,
  stockQuantity: 3,
  active: true,
);

const _coffee = SaleItem(
  productId: 2,
  name: 'Café moulu 250 g',
  barcode: '6111000000024',
  unitPriceCents: 2450,
  stockQuantity: 10,
  active: true,
);

void main() {
  test('adds a product and caps quantity at local stock', () {
    var cart = SaleCart.empty.add(_water);
    expect(cart.itemCount, 1);
    expect(cart.totalCents, 600);

    cart = cart.add(_water).add(_water).add(_water);
    expect(cart.itemCount, 3);
    expect(cart.totalCents, 1800);

    final capped = cart.add(_water);
    expect(identical(cart, capped), isTrue);
  });

  test('decrement removes the line at zero', () {
    final cart = SaleCart.empty.add(_water).add(_coffee);
    expect(cart.itemCount, 2);

    final afterWater = cart.decrement(_water.productId);
    expect(afterWater.itemCount, 1);
    expect(afterWater.lineFor(_water.productId), isNull);
    expect(afterWater.lineFor(_coffee.productId)?.quantity, 1);
  });

  test('line and global discounts reduce the total without going negative', () {
    final cart = SaleCart.empty
        .add(_coffee)
        .add(_coffee)
        .setLineDiscount(_coffee.productId, 500)
        .setGlobalDiscount(300);

    expect(cart.subtotalCents, 4900);
    expect(cart.lineDiscountCents, 500);
    expect(cart.globalDiscountCents, 300);
    expect(cart.totalCents, 4100);

    final clamped = cart.setGlobalDiscount(999999);
    expect(clamped.globalDiscountCents, 4400);
    expect(clamped.totalCents, 0);
  });

  test('inactive and out-of-stock items cannot enter the cart', () {
    const inactive = SaleItem(
      productId: 3,
      name: 'Produit inactif',
      barcode: '6111000000031',
      unitPriceCents: 100,
      stockQuantity: 4,
      active: false,
    );
    const emptyStock = SaleItem(
      productId: 4,
      name: 'Produit en rupture',
      barcode: '6111000000048',
      unitPriceCents: 100,
      stockQuantity: 0,
      active: true,
    );

    expect(SaleCart.empty.add(inactive).isEmpty, isTrue);
    expect(SaleCart.empty.add(emptyStock).isEmpty, isTrue);
  });

  test('money parsing and formatting use centimes', () {
    expect(parseMadToCents('12'), 1200);
    expect(parseMadToCents('12,5'), 1250);
    expect(parseMadToCents('12.50'), 1250);
    expect(parseMadToCents('0,05'), 5);
    expect(parseMadToCents(''), isNull);
    expect(parseMadToCents('-1'), isNull);
    expect(formatMad(1250), '12,50 MAD');
    expect(formatMad(5), '0,05 MAD');
  });

  test('generated UUID is v4-shaped', () {
    final uuid = generateUuidV4();
    expect(
      RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
          .hasMatch(uuid),
      isTrue,
    );
  });
}
