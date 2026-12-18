import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../components/ui/primitives.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../data/report_repository.dart';
import '../domain/replenishment_plan.dart';

/// Demand-based restock suggestions built from the existing reports API.
class ReplenishmentPage extends StatefulWidget {
  const ReplenishmentPage({super.key, required this.repository});

  final ReportRepository? repository;

  @override
  State<ReplenishmentPage> createState() => _ReplenishmentPageState();
}

class _ReplenishmentPageState extends State<ReplenishmentPage> {
  var _historyDays = 30;
  var _targetDays = 14;
  var _loading = true;
  var _copying = false;
  String? _error;
  var _plan = <ReplenishmentItem>[];

  @override
  void initState() {
    super.initState();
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
      final today = DateTime.now();
      final end = DateTime(today.year, today.month, today.day);
      final start = end.subtract(Duration(days: _historyDays - 1));
      final salesFuture = repository.fetchSales(
        from: start,
        to: end,
        groupBy: 'product',
      );
      final stockFuture = repository.fetchStock();
      final sales = await salesFuture;
      final stock = await stockFuture;
      if (!mounted) return;
      setState(() {
        _plan = buildReplenishmentPlan(
          stock: stock,
          productSales: sales.rows,
          historyDays: _historyDays,
          targetDays: _targetDays,
        );
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de calculer les suggestions. Réessayez.';
      });
    }
  }

  Future<void> _copyOrder() async {
    final suggestions = _plan
        .where((item) => item.recommendedQuantity > 0)
        .toList(growable: false);
    if (suggestions.isEmpty) return;

    setState(() => _copying = true);
    final lines = [
      'Proposition de réassort SyncPOS',
      'Couverture cible : $_targetDays jours',
      '',
      for (final item in suggestions)
        '${item.product.name} — ${item.recommendedQuantity} unité(s)',
    ];
    try {
      await Clipboard.setData(ClipboardData(text: lines.join('\n')));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Liste copiée.')));
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  void _changeParameters({int? historyDays, int? targetDays}) {
    setState(() {
      _historyDays = historyDays ?? _historyDays;
      _targetDays = targetDays ?? _targetDays;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final suggestions = _plan.where((item) => item.recommendedQuantity > 0);
    final totalUnits = suggestions.fold<int>(
      0,
      (total, item) => total + item.recommendedQuantity,
    );
    final urgentCount = _plan.where((item) {
      final cover = item.daysOfCover;
      return cover != null && cover <= 7;
    }).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Réassort intelligent',
          description: 'Anticipez les ruptures à partir des ventes récentes et préparez votre prochaine commande.',
          actions: [
            OutlinedButton.icon(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Actualiser'),
            ),
            FilledButton.icon(
              onPressed: _loading || _copying || totalUnits == 0
                  ? null
                  : _copyOrder,
              icon: _copying
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.content_copy_outlined, size: 18),
              label: const Text('Copier la commande'),
            ),
          ],
        ),
        const SizedBox(height: DesignTokens.gridGap),
        Panel(
          child: Wrap(
            spacing: 24,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _FilterControl<int>(
                label: 'Historique analysé',
                value: _historyDays,
                options: const {30: '30 jours', 60: '60 jours', 90: '90 jours'},
                onChanged: (value) => _changeParameters(historyDays: value),
              ),
              _FilterControl<int>(
                label: 'Couverture cible',
                value: _targetDays,
                options: const {7: '7 jours', 14: '14 jours', 30: '30 jours'},
                onChanged: (value) => _changeParameters(targetDays: value),
              ),
              Text(
                'Les propositions sont indicatives et ne modifient pas le stock.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: DesignTokens.gridGap),
        if (_error != null)
          Panel(
            child: Row(
              children: [
                const Icon(
                  Icons.cloud_off_outlined,
                  color: DesignTokens.statusWarning,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(_error!, style: theme.textTheme.bodyMedium),
                ),
                TextButton(onPressed: _load, child: const Text('Réessayer')),
              ],
            ),
          )
        else if (_loading)
          const Panel(
            child: Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          )
        else ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final gap = DesignTokens.gridGap;
              final width = constraints.maxWidth >= 720
                  ? (constraints.maxWidth - 2 * gap) / 3
                  : constraints.maxWidth >= 480
                  ? (constraints.maxWidth - gap) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  SizedBox(
                    width: width,
                    child: MetricCard(
                      label: 'Produits à recommander',
                      value:
                          '${_plan.where((item) => item.recommendedQuantity > 0).length}',
                      caption: 'Basé sur $_historyDays jours de ventes',
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: MetricCard(
                      label: 'Unités suggérées',
                      value: '$totalUnits',
                      caption: 'Pour couvrir $_targetDays jours',
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: MetricCard(
                      label: 'Rupture sous 7 jours',
                      value: '$urgentCount',
                      caption: 'Produits avec ventes récentes',
                      tone: urgentCount > 0
                          ? MetricTone.warning
                          : MetricTone.success,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: DesignTokens.gridGap),
          Panel(
            padding: EdgeInsets.zero,
            child: _plan.isEmpty
                ? const EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: 'Aucun produit actif',
                    message: 'Ajoutez des produits au catalogue pour obtenir des suggestions.',
                  )
                : Column(
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(DesignTokens.cardPadding),
                        child: SectionHeader(
                          title: 'Priorités de réassort',
                          subtitle: 'La couverture est calculée depuis la cadence moyenne estimée.',
                        ),
                      ),
                      const Divider(height: 1),
                      for (var index = 0; index < _plan.length; index++) ...[
                        if (index > 0) const Divider(height: 1),
                        _ReplenishmentRow(item: _plan[index]),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            'Estimation : chiffre d’affaires brut par produit ÷ prix actuel. '
            'Une variation de prix ou un nom de produit en double peut réduire '
            'la précision.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _FilterControl<T> extends StatelessWidget {
  const _FilterControl({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label : ', style: Theme.of(context).textTheme.labelMedium),
        DropdownButton<T>(
          value: value,
          isDense: true,
          underline: const SizedBox.shrink(),
          items: [
            for (final entry in options.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      ],
    );
  }
}

class _ReplenishmentRow extends StatelessWidget {
  const _ReplenishmentRow({required this.item});

  final ReplenishmentItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = item.daysOfCover;
    final tone = item.hasAmbiguousName
        ? MetricTone.neutral
        : cover != null && cover <= 7
        ? MetricTone.danger
        : item.recommendedQuantity > 0
        ? MetricTone.warning
        : MetricTone.success;
    final status = item.hasAmbiguousName
        ? 'Nom en double · estimation ignorée'
        : cover == null
        ? 'Pas de ventes récentes'
        : cover <= 7
        ? 'Urgent · moins de 7 jours'
        : item.recommendedQuantity > 0
        ? 'À recommander'
        : 'Stock suffisant';

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: DesignTokens.cardPadding,
        vertical: 12,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.product.name, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              StatusPill(label: status, tone: tone),
              const SizedBox(height: 6),
              Text(
                'Stock ${item.product.stockQuantity} · '
                '${item.estimatedDailyUnits == null ? 'cadence inconnue' : '${item.estimatedDailyUnits!.toStringAsFixed(1)} unité(s)/jour'}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          );
          final recommendation = Column(
            crossAxisAlignment: constraints.maxWidth < 520
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.end,
            children: [
              Text(
                item.recommendedQuantity > 0
                    ? '+${item.recommendedQuantity} unités'
                    : '—',
                style: context.syncText.priceTag.copyWith(
                  color: item.recommendedQuantity > 0
                      ? DesignTokens.accentPrimary
                      : DesignTokens.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                cover == null
                    ? 'Couverture inconnue'
                    : '${cover.isFinite ? cover.toStringAsFixed(0) : '∞'} jours de stock',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 2),
              Text(
                formatMad(item.product.priceCents),
                style: theme.textTheme.bodySmall,
              ),
            ],
          );

          if (constraints.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [details, const SizedBox(height: 12), recommendation],
            );
          }
          return Row(
            children: [
              Expanded(child: details),
              const SizedBox(width: 12),
              recommendation,
            ],
          );
        },
      ),
    );
  }
}
