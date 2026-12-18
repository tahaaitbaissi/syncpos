import '../data/report_repository.dart';

/// Demand estimate and restock recommendation for one catalogue item.
class ReplenishmentItem {
  const ReplenishmentItem({
    required this.product,
    required this.estimatedDailyUnits,
    required this.daysOfCover,
    required this.recommendedQuantity,
    required this.hasAmbiguousName,
  });

  final StockReportRow product;
  final double? estimatedDailyUnits;
  final double? daysOfCover;
  final int recommendedQuantity;
  final bool hasAmbiguousName;

  bool get hasSalesHistory => estimatedDailyUnits != null;
}

/// Builds a conservative restock plan from the existing sales and stock reports.
///
/// The sales endpoint reports gross revenue by product name rather than units.
/// Units are therefore approximated using the current price and clearly remain
/// an estimate. Duplicate product names are marked ambiguous and excluded from
/// recommendations instead of assigning the same sales to multiple products.
List<ReplenishmentItem> buildReplenishmentPlan({
  required List<StockReportRow> stock,
  required List<SalesReportRow> productSales,
  required int historyDays,
  required int targetDays,
}) {
  final grossByName = <String, int>{};
  for (final row in productSales) {
    final name = row.key.trim().toLowerCase();
    grossByName.update(
      name,
      (gross) => gross + row.grossCents,
      ifAbsent: () => row.grossCents,
    );
  }

  final productCountByName = <String, int>{};
  for (final product in stock) {
    final name = product.name.trim().toLowerCase();
    productCountByName.update(name, (count) => count + 1, ifAbsent: () => 1);
  }

  final plan = <ReplenishmentItem>[];
  for (final product in stock.where((product) => product.active)) {
    final name = product.name.trim().toLowerCase();
    final ambiguous = (productCountByName[name] ?? 0) > 1;
    final grossCents = grossByName[name] ?? 0;
    final hasHistory = grossCents > 0;
    final dailyUnits = !ambiguous && hasHistory && product.priceCents > 0
        ? grossCents / product.priceCents / historyDays
        : null;
    final daysOfCover = dailyUnits != null && dailyUnits > 0
        ? product.stockQuantity / dailyUnits
        : null;
    final recommended = dailyUnits == null
        ? 0
        : ((dailyUnits * targetDays).ceil() - product.stockQuantity)
              .clamp(0, 1 << 30)
              .toInt();

    plan.add(
      ReplenishmentItem(
        product: product,
        estimatedDailyUnits: dailyUnits,
        daysOfCover: daysOfCover,
        recommendedQuantity: recommended,
        hasAmbiguousName: ambiguous,
      ),
    );
  }

  plan.sort((a, b) {
    if (a.hasSalesHistory != b.hasSalesHistory) {
      return a.hasSalesHistory ? -1 : 1;
    }
    final aCover = a.daysOfCover ?? double.infinity;
    final bCover = b.daysOfCover ?? double.infinity;
    return aCover.compareTo(bCover);
  });
  return plan;
}
