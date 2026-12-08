import '../../../core/api/api_client.dart';

class SalesReportTotals {
  const SalesReportTotals({
    required this.grossCents,
    required this.discountCents,
    required this.netCents,
    required this.transactionCount,
  });

  final int grossCents;
  final int discountCents;
  final int netCents;
  final int transactionCount;

  static SalesReportTotals fromJson(Map<String, dynamic> json) {
    return SalesReportTotals(
      grossCents: _cents(json['gross_sales']),
      discountCents: _cents(json['discounts']),
      netCents: _cents(json['net_sales']),
      transactionCount: (json['transaction_count'] as num).toInt(),
    );
  }
}

class SalesReportRow {
  const SalesReportRow({
    required this.key,
    required this.grossCents,
    required this.discountCents,
    required this.netCents,
    required this.transactionCount,
  });

  final String key;
  final int grossCents;
  final int discountCents;
  final int netCents;
  final int transactionCount;

  static SalesReportRow fromJson(Map<String, dynamic> json) {
    return SalesReportRow(
      key: json['key'] as String,
      grossCents: _cents(json['gross_sales']),
      discountCents: _cents(json['discounts']),
      netCents: _cents(json['net_sales']),
      transactionCount: (json['transaction_count'] as num).toInt(),
    );
  }
}

class SalesReport {
  const SalesReport({required this.totals, required this.rows});

  final SalesReportTotals totals;
  final List<SalesReportRow> rows;

  static SalesReport fromJson(Map<String, dynamic> json) {
    return SalesReport(
      totals: SalesReportTotals.fromJson(
        (json['totals'] as Map).cast<String, dynamic>(),
      ),
      rows: (json['rows'] as List)
          .map((row) => SalesReportRow.fromJson(
                (row as Map).cast<String, dynamic>(),
              ))
          .toList(),
    );
  }
}

class StockReportRow {
  const StockReportRow({
    required this.productId,
    required this.name,
    required this.category,
    required this.stockQuantity,
    required this.priceCents,
    required this.active,
  });

  final int productId;
  final String name;
  final String? category;
  final int stockQuantity;
  final int priceCents;
  final bool active;

  static StockReportRow fromJson(Map<String, dynamic> json) {
    return StockReportRow(
      productId: (json['product_id'] as num).toInt(),
      name: json['name'] as String,
      category: json['category'] as String?,
      stockQuantity: (json['stock_quantity'] as num).toInt(),
      priceCents: _cents(json['price']),
      active: json['active'] as bool? ?? true,
    );
  }
}

/// Manager reporting operations.
abstract class ReportRepository {
  Future<SalesReport> fetchSales({
    required DateTime from,
    required DateTime to,
    required String groupBy,
  });

  Future<List<StockReportRow>> fetchStock();
}

/// HTTP implementation of the reporting repository.
class HttpReportRepository implements ReportRepository {
  const HttpReportRepository(this._client);

  final ApiClient _client;

  @override
  Future<SalesReport> fetchSales({
    required DateTime from,
    required DateTime to,
    required String groupBy,
  }) async {
    final body = await _client.get(
      '/api/v1/reports/sales',
      query: {
        'from': _date(from),
        'to': _date(to),
        'group_by': groupBy,
      },
    );
    return SalesReport.fromJson((body as Map).cast<String, dynamic>());
  }

  @override
  Future<List<StockReportRow>> fetchStock() async {
    final body = await _client.get('/api/v1/reports/stock');
    final items = (body as Map)['items'] as List;
    return items
        .map((item) => StockReportRow.fromJson((item as Map).cast<String, dynamic>()))
        .toList();
  }
}

String _date(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

int _cents(Object? value) => (((value as num?) ?? 0) * 100).round();
