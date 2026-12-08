import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/core/theme/app_theme.dart';
import 'package:syncpos_app/features/manager/data/report_repository.dart';
import 'package:syncpos_app/features/manager/presentation/manager_reports_page.dart';

class _FakeReportRepository implements ReportRepository {
  @override
  Future<SalesReport> fetchSales({
    required DateTime from,
    required DateTime to,
    required String groupBy,
  }) async {
    return const SalesReport(
      totals: SalesReportTotals(
        grossCents: 120000,
        discountCents: 5000,
        netCents: 115000,
        transactionCount: 12,
      ),
      rows: [
        SalesReportRow(
          key: '2026-12-08',
          grossCents: 120000,
          discountCents: 5000,
          netCents: 115000,
          transactionCount: 12,
        ),
      ],
    );
  }

  @override
  Future<List<StockReportRow>> fetchStock() async {
    return const [
      StockReportRow(
        productId: 1,
        name: 'Eau minérale',
        category: 'Boissons',
        stockQuantity: 4,
        priceCents: 650,
        active: true,
      ),
    ];
  }
}

void main() {
  testWidgets('manager reports render totals, rows and stock', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ManagerReportsPage(repository: _FakeReportRepository()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rapports'), findsOneWidget);
    expect(find.text('1200,00 MAD'), findsWidgets);
    expect(find.text('2026-12-08'), findsOneWidget);
    expect(find.text('Eau minérale'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });
}
