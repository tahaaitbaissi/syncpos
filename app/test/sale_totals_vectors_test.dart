import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/features/sale/domain/sale_cart.dart';

void main() {
  test('Dart totals match the shared sale vectors', () {
    final file = File('../testdata/sale-totals-vectors.json');
    expect(file.existsSync(), isTrue, reason: 'Shared vectors must be present.');
    final vectors = (jsonDecode(file.readAsStringSync()) as List)
        .cast<Map<String, dynamic>>();

    for (final vector in vectors) {
      final name = vector['name'] as String;
      final lines = (vector['lines'] as List).cast<Map<String, dynamic>>();
      var cart = SaleCart.empty;

      for (var index = 0; index < lines.length; index++) {
        final line = lines[index];
        final item = SaleItem(
          productId: index + 1,
          name: 'Vector line ${index + 1}',
          barcode: '000000000000$index',
          unitPriceCents: (line['unitPriceCents'] as num).toInt(),
          stockQuantity: 999,
          active: true,
        );
        final quantity = (line['quantity'] as num).toInt();
        for (var count = 0; count < quantity; count++) {
          cart = cart.add(item);
        }
        final discount = (line['discountCents'] as num).toInt();
        if (discount > 0) {
          cart = cart.setLineDiscount(item.productId, discount);
        }
      }

      final globalDiscount = (vector['globalDiscountCents'] as num).toInt();
      if (globalDiscount > 0) {
        cart = cart.setGlobalDiscount(globalDiscount);
      }

      final expectedLineTotals =
          (vector['lineTotalsCents'] as List).map((value) => (value as num).toInt()).toList();
      final actualLineTotals =
          cart.lines.map((line) => line.lineTotalCents).toList();
      final expectedTotal = (vector['totalCents'] as num).toInt();

      expect(actualLineTotals, expectedLineTotals, reason: '$name line totals');
      expect(cart.totalCents, expectedTotal, reason: '$name total');
    }
  });
}
