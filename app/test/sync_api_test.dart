import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/features/sync/data/sync_api.dart';

void main() {
  test('serializes the backend snake_case sync contract', () {
    final payload = SyncBatchPayload(
      deviceId: 'POS-LOCAL-01',
      syncTimestamp: DateTime.utc(2026, 12, 8, 12),
      transactions: [
        SyncTransactionPayload(
          uuid: '11111111-1111-4111-8111-111111111111',
          clientCreatedAt: DateTime.utc(2026, 12, 8, 11),
          reportedTotalCents: 650,
          globalDiscountCents: 0,
          paymentMethod: 'CASH',
          lines: const [
            SyncLinePayload(
              productId: 1,
              quantity: 1,
              unitPriceCents: 650,
              discountCents: 0,
            ),
          ],
        ),
      ],
    );

    final json = payload.toJson();
    expect(json['device_id'], 'POS-LOCAL-01');
    expect(json['sync_timestamp'], '2026-12-08T12:00:00.000Z');
    final transaction = (json['transactions'] as List).single as Map;
    expect(transaction['client_created_at'], '2026-12-08T11:00:00.000Z');
    expect(transaction['reported_total_amount'], '6.50');
    expect(transaction['global_discount_amount'], '0.00');
    expect(transaction['payment_method'], 'CASH');
    final line = (transaction['line_items'] as List).single as Map;
    expect(line['product_id'], 1);
    expect(line['unit_price'], '6.50');
    expect(line['discount_amount'], '0.00');
  });

  test('parses per-item results', () {
    final outcome = SyncBatchOutcome.fromJson({
      'batch_id': 'batch-1',
      'received_at': '2026-12-08T12:00:00Z',
      'summary': {'accepted': 1, 'duplicate': 0, 'rejected': 0, 'retry': 0},
      'results': [
        {
          'uuid': '11111111-1111-4111-8111-111111111111',
          'status': 'ACCEPTED',
          'transaction_uuid': '11111111-1111-4111-8111-111111111111',
          'total_amount': 6.5,
          'error_code': null,
          'message': null,
          'retryable': false,
        },
      ],
    });

    expect(outcome.batchId, 'batch-1');
    expect(outcome.results.single.accepted, isTrue);
    expect(outcome.results.single.totalAmount, '6.5');
  });
}
