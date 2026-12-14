// Payload builders and parsers for SyncPOS QR codes.
//
// Product QR codes encode `syncpos://product/<barcode>` so a scanned label
// can be distinguished from an arbitrary external QR code. Receipt QR codes
// encode `syncpos://sale/<uuid>`.

/// QR payload printed on a product label.
String productQrPayload(String barcode) =>
    'syncpos://product/${barcode.trim()}';

/// QR payload printed on a sale receipt.
String saleReceiptQrPayload(String uuid) => 'syncpos://sale/${uuid.trim()}';

/// Extracts a product barcode from a scanned value.
///
/// Accepts a plain barcode, a SyncPOS product payload, or a URL carrying a
/// `barcode`/`code` query parameter. Returns `null` for sale receipts and
/// unrelated external codes.
String? extractProductBarcode(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) {
    return null;
  }
  if (value.startsWith('syncpos://sale/')) {
    return null;
  }
  if (value.startsWith('syncpos://product/')) {
    final code = value.substring('syncpos://product/'.length).trim();
    return code.isEmpty ? null : code.replaceAll(' ', '');
  }

  final uri = Uri.tryParse(value);
  if (uri != null && uri.hasQuery) {
    final code = uri.queryParameters['barcode'] ?? uri.queryParameters['code'];
    if (code != null && code.trim().isNotEmpty) {
      return code.trim().replaceAll(' ', '');
    }
  }
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return null;
  }
  return value.replaceAll(' ', '');
}

/// Extracts a sale UUID from a scanned receipt QR code.
String? extractSaleUuid(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.startsWith('syncpos://sale/')) {
    final uuid = value.substring('syncpos://sale/'.length).trim();
    return uuid.isEmpty ? null : uuid;
  }
  return RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      ).hasMatch(value)
      ? value
      : null;
}
