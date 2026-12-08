import '../../../core/api/api_client.dart';

/// One line in a sync transaction.
class SyncLinePayload {
  const SyncLinePayload({
    required this.productId,
    required this.quantity,
    required this.unitPriceCents,
    required this.discountCents,
  });

  final int productId;
  final int quantity;
  final int unitPriceCents;
  final int discountCents;

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'quantity': quantity,
        'unit_price': _amount(unitPriceCents),
        'discount_amount': _amount(discountCents),
      };
}

/// One transaction in a sync batch.
class SyncTransactionPayload {
  const SyncTransactionPayload({
    required this.uuid,
    required this.clientCreatedAt,
    required this.reportedTotalCents,
    required this.globalDiscountCents,
    required this.paymentMethod,
    required this.lines,
  });

  final String uuid;
  final DateTime clientCreatedAt;
  final int reportedTotalCents;
  final int globalDiscountCents;
  final String paymentMethod;
  final List<SyncLinePayload> lines;

  Map<String, dynamic> toJson() => {
        'uuid': uuid,
        'client_created_at': clientCreatedAt.toUtc().toIso8601String(),
        'reported_total_amount': _amount(reportedTotalCents),
        'global_discount_amount': _amount(globalDiscountCents),
        'payment_method': paymentMethod,
        'line_items': lines.map((line) => line.toJson()).toList(),
      };
}

/// Batch envelope sent to the server.
class SyncBatchPayload {
  const SyncBatchPayload({
    required this.deviceId,
    required this.syncTimestamp,
    required this.transactions,
  });

  final String deviceId;
  final DateTime syncTimestamp;
  final List<SyncTransactionPayload> transactions;

  Map<String, dynamic> toJson() => {
        'device_id': deviceId,
        'sync_timestamp': syncTimestamp.toUtc().toIso8601String(),
        'transactions': transactions.map((item) => item.toJson()).toList(),
      };
}

/// Server outcome for one transaction.
class SyncItemOutcome {
  const SyncItemOutcome({
    required this.uuid,
    required this.status,
    required this.retryable,
    this.transactionUuid,
    this.totalAmount,
    this.errorCode,
    this.message,
  });

  final String uuid;
  final String status;
  final bool retryable;
  final String? transactionUuid;
  final String? totalAmount;
  final String? errorCode;
  final String? message;

  bool get accepted => status == 'ACCEPTED' || status == 'DUPLICATE';
  bool get retry => status == 'RETRY';
  bool get rejected => status == 'REJECTED';

  static SyncItemOutcome fromJson(Map<String, dynamic> json) {
    return SyncItemOutcome(
      uuid: json['uuid'] as String,
      status: json['status'] as String,
      retryable: json['retryable'] as bool? ?? false,
      transactionUuid: json['transaction_uuid'] as String?,
      totalAmount: json['total_amount']?.toString(),
      errorCode: json['error_code'] as String?,
      message: json['message'] as String?,
    );
  }
}

/// Batch response returned by the server.
class SyncBatchOutcome {
  const SyncBatchOutcome({
    required this.batchId,
    required this.receivedAt,
    required this.results,
  });

  final String batchId;
  final DateTime receivedAt;
  final List<SyncItemOutcome> results;

  static SyncBatchOutcome fromJson(Map<String, dynamic> json) {
    return SyncBatchOutcome(
      batchId: json['batch_id'] as String,
      receivedAt: DateTime.parse(json['received_at'] as String),
      results: (json['results'] as List)
          .map((item) => SyncItemOutcome.fromJson(
                (item as Map).cast<String, dynamic>(),
              ))
          .toList(),
    );
  }
}

/// Sync transport boundary.
abstract class SyncApi {
  Future<SyncBatchOutcome> send(SyncBatchPayload payload);
}

/// HTTP sync transport.
class HttpSyncApi implements SyncApi {
  const HttpSyncApi(this._client);

  final ApiClient _client;

  @override
  Future<SyncBatchOutcome> send(SyncBatchPayload payload) async {
    final body = await _client.post(
      '/api/v1/sync/transactions',
      body: payload.toJson(),
    );
    return SyncBatchOutcome.fromJson((body as Map).cast<String, dynamic>());
  }
}

String _amount(int cents) {
  final whole = cents ~/ 100;
  final fraction = (cents % 100).toString().padLeft(2, '0');
  return '$whole.$fraction';
}
