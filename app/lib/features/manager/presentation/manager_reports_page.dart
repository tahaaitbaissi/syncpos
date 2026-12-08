import 'package:flutter/material.dart';

import '../../../components/ui/primitives.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../data/report_repository.dart';

/// Manager sales and stock reports.
class ManagerReportsPage extends StatefulWidget {
  const ManagerReportsPage({super.key, required this.repository});

  final ReportRepository? repository;

  @override
  State<ManagerReportsPage> createState() => _ManagerReportsPageState();
}

class _ManagerReportsPageState extends State<ManagerReportsPage> {
  late DateTimeRange _range;
  var _groupBy = 'day';
  var _loading = true;
  var _busy = false;
  String? _error;
  SalesReport? _sales;
  var _stock = <StockReportRow>[];

  static const _groups = {
    'day': 'Jour',
    'product': 'Produit',
    'category': 'Catégorie',
    'cashier': 'Caissier',
  };

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    _range = DateTimeRange(
      start: DateTime(today.year, today.month, today.day)
          .subtract(const Duration(days: 29)),
      end: DateTime(today.year, today.month, today.day),
    );
    _load();
  }

  Future<void> _load() async {
    final repository = widget.repository;
    if (repository == null) {
      setState(() {
        _loading = false;
        _error = 'Les rapports ne sont pas disponibles.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final salesFuture = repository.fetchSales(
        from: _range.start,
        to: _range.end,
        groupBy: _groupBy,
      );
      final stockFuture = repository.fetchStock();
      final sales = await salesFuture;
      final stock = await stockFuture;
      if (!mounted) {
        return;
      }
      setState(() {
        _sales = sales;
        _stock = stock;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Impossible de charger les rapports.';
      });
    }
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _range,
      helpText: 'Période du rapport',
      saveText: 'Appliquer',
    );
    if (picked != null && mounted) {
      setState(() => _range = picked);
      await _load();
    }
  }

  Future<void> _refresh() async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    await _load();
    if (mounted) {
      setState(() => _busy = false);
    }
  }

  String get _rangeLabel {
    String format(DateTime date) {
      final day = date.day.toString().padLeft(2, '0');
      final month = date.month.toString().padLeft(2, '0');
      return '$day/$month/${date.year}';
    }

    return '${format(_range.start)} → ${format(_range.end)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sales = _sales;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Rapports',
          description: 'Ventes et stock consolidés par période.',
          actions: [
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickRange,
              icon: const Icon(Icons.date_range_outlined, size: 18),
              label: Text(_rangeLabel),
            ),
            FilledButton.icon(
              onPressed: _busy ? null : _refresh,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 18),
              label: const Text('Actualiser'),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: DesignTokens.statusDanger,
            ),
          ),
        ],
        const SizedBox(height: DesignTokens.gridGap),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else ...[
          if (sales != null)
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final cardWidth = width >= 720
                    ? (width - DesignTokens.gridGap * 3) / 4
                    : width >= 600
                        ? (width - DesignTokens.gridGap) / 2
                        : width;
                return Wrap(
                  spacing: DesignTokens.gridGap,
                  runSpacing: DesignTokens.gridGap,
                  children: [
                    SizedBox(
                      width: cardWidth,
                      child: MetricCard(
                        label: 'CA brut',
                        value: formatMad(sales.totals.grossCents),
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: MetricCard(
                        label: 'Remises',
                        value: formatMad(sales.totals.discountCents),
                        tone: MetricTone.warning,
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: MetricCard(
                        label: 'CA net',
                        value: formatMad(sales.totals.netCents),
                        tone: MetricTone.success,
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: MetricCard(
                        label: 'Transactions',
                        value: '${sales.totals.transactionCount}',
                      ),
                    ),
                  ],
                );
              },
            ),
          const SizedBox(height: DesignTokens.gridGap),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: SectionHeader(
                        title: 'Ventes',
                        subtitle: 'Transactions acceptées uniquement',
                      ),
                    ),
                    SizedBox(
                      width: 180,
                      child: DropdownButtonFormField<String>(
                        initialValue: _groupBy,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Grouper par'),
                        items: [
                          for (final entry in _groups.entries)
                            DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                        ],
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setState(() => _groupBy = value);
                          _load();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (sales == null || sales.rows.isEmpty)
                  const EmptyState(
                    icon: Icons.bar_chart_outlined,
                    title: 'Aucune vente sur la période',
                    message: 'Modifiez la période ou synchronisez les ventes en attente.',
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowHeight: 42,
                      dataRowMinHeight: 48,
                      dataRowMaxHeight: 56,
                      columns: const [
                        DataColumn(label: Text('Groupe')),
                        DataColumn(label: Text('Brut')),
                        DataColumn(label: Text('Remises')),
                        DataColumn(label: Text('Net')),
                        DataColumn(label: Text('Transactions')),
                      ],
                      rows: [
                        for (final row in sales.rows)
                          DataRow(
                            cells: [
                              DataCell(Text(row.key)),
                              DataCell(Text(formatMad(row.grossCents))),
                              DataCell(Text(formatMad(row.discountCents))),
                              DataCell(Text(formatMad(row.netCents))),
                              DataCell(Text('${row.transactionCount}')),
                            ],
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: DesignTokens.gridGap),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(
                  title: 'Stock',
                  subtitle: 'Photo actuelle du catalogue',
                ),
                const SizedBox(height: 10),
                if (_stock.isEmpty)
                  const EmptyState(
                    icon: Icons.inventory_outlined,
                    title: 'Aucun stock disponible',
                    message: 'Le catalogue ne contient aucun produit.',
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowHeight: 42,
                      dataRowMinHeight: 48,
                      dataRowMaxHeight: 56,
                      columns: const [
                        DataColumn(label: Text('Produit')),
                        DataColumn(label: Text('Catégorie')),
                        DataColumn(label: Text('Stock')),
                        DataColumn(label: Text('Prix')),
                        DataColumn(label: Text('Valeur')),
                      ],
                      rows: [
                        for (final row in _stock)
                          DataRow(
                            cells: [
                              DataCell(
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 260),
                                  child: Text(
                                    row.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              DataCell(Text(row.category ?? '—')),
                              DataCell(
                                Text(
                                  '${row.stockQuantity}',
                                  style: context.syncText.priceTag.copyWith(
                                    color: row.stockQuantity <= 5
                                        ? DesignTokens.stockLow
                                        : DesignTokens.textPrimary,
                                  ),
                                ),
                              ),
                              DataCell(Text(formatMad(row.priceCents))),
                              DataCell(
                                Text(
                                  formatMad(row.priceCents * row.stockQuantity),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
