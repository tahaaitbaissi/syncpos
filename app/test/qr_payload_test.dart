import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/qr/qr_payload.dart';

void main() {
  group('product QR payload', () {
    test('builds and extracts a product payload', () {
      final payload = productQrPayload('6111000000017');
      expect(payload, 'syncpos://product/6111000000017');
      expect(extractProductBarcode(payload), '6111000000017');
    });

    test('accepts a plain barcode', () {
      expect(extractProductBarcode(' 6111 0000 0001 7 '), '6111000000017');
      expect(extractProductBarcode('6111000000017'), '6111000000017');
    });

    test('accepts a barcode query parameter', () {
      expect(
        extractProductBarcode('https://example.test/p?barcode=6111000000017'),
        '6111000000017',
      );
      expect(
        extractProductBarcode('syncpos://product?code=6111000000017'),
        '6111000000017',
      );
    });

    test('rejects sale receipts and unrelated URLs', () {
      expect(extractProductBarcode('syncpos://sale/abc-123'), isNull);
      expect(extractProductBarcode('https://example.test/product/1'), isNull);
      expect(extractProductBarcode(''), isNull);
      expect(extractProductBarcode(null), isNull);
    });
  });

  group('sale receipt QR payload', () {
    const uuid = '6b931591-a4f6-4052-ac3f-0b57884a2322';

    test('builds and extracts a receipt payload', () {
      final payload = saleReceiptQrPayload(uuid);
      expect(payload, 'syncpos://sale/$uuid');
      expect(extractSaleUuid(payload), uuid);
      expect(extractProductBarcode(payload), isNull);
    });

    test('accepts a plain UUID and rejects other values', () {
      expect(extractSaleUuid(uuid), uuid);
      expect(extractSaleUuid('6111000000017'), isNull);
      expect(extractSaleUuid('not-a-uuid'), isNull);
    });
  });
}
