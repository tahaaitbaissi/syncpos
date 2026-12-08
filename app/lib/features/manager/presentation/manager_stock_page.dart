import 'package:flutter/material.dart';

import '../../../components/ui/primitives.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/money_format.dart';
import '../data/manager_repository.dart';

/// Manager stock: current levels, adjustments and the movement ledger.
class ManagerStockPage extends StatefulWidget {
  const ManagerStockPage({super.key, required this.repository});

  final ManagerRepository? repository;

  @override
  State<ManagerStockPage> createState() => _ManagerStockPageState();
}

class _ManagerStockPageState extends State<ManagerStockPage> {
  var _loading = true;
  var _busy = false;
  String? _error;
  var _products = <ManagerProduct>[];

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
        _error = 'Le stock manager n’est pas disponible.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final products = await repository.fetchProducts();
      if (!mounted) {
        return;
      }
      setState(() {
        _products = products;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Impossible de charger le stock.';
      });
    }
  }

  Future<void> _adjust(ManagerProduct product) async {
    final repository = widget.repository;
    if (repository == null) {
      return;
    }
    final result = await showDialog<_StockAdjustment>(
      context: context,
      builder: (context) => _StockAdjustmentDialog(product: product),
    );
    if (result == null || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await repository.adjustStock(product.id, result.delta, result.reason);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('Stock ajusté.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Ajustement refusé. Vérifiez la quantité.')),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _history(ManagerProduct product) async {
    final repository = widget.repository;
    if (repository == null) {
      return;
    }
    final movements = await repository.fetchMovements(product.id);
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Mouvements · ${product.name}'),
        content: SizedBox(
          width: 520,
          child: movements.isEmpty
              ? const Text('Aucun mouvement enregistré.')
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var index = 0; index < movements.length; index++) ...[
                        if (index > 0) const Divider(),
                        _MovementRow(movement: movements[index]),
                      ],
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Stock',
          description: 'Niveaux, ajustements et historique des mouvements.',
          actions: [
            OutlinedButton.icon(
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh, size: 18),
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
        Panel(
          padding: EdgeInsets.zero,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              : _products.isEmpty
                  ? const EmptyState(
                      icon: Icons.inventory_outlined,
                      title: 'Aucun produit',
                      message: 'Le catalogue est vide ou indisponible.',
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowHeight: 42,
                        dataRowMinHeight: 52,
                        dataRowMaxHeight: 64,
                        columns: const [
                          DataColumn(label: Text('Produit')),
                          DataColumn(label: Text('Code-barres')),
                          DataColumn(label: Text('Prix')),
                          DataColumn(label: Text('Stock')),
                          DataColumn(label: Text('Actions')),
                        ],
                        rows: [
                          for (final product in _products)
                            DataRow(
                              cells: [
                                DataCell(
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 260),
                                    child: Text(
                                      product.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                DataCell(Text(product.barcode, style: context.syncText.barcode)),
                                DataCell(Text(formatMad(product.priceCents), style: context.syncText.priceTag)),
                                DataCell(
                                  Text(
                                    '${product.stockQuantity}',
                                    style: context.syncText.priceTag.copyWith(
                                      color: product.stockQuantity <= 5
                                          ? DesignTokens.stockLow
                                          : DesignTokens.textPrimary,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      OutlinedButton(
                                        onPressed: _busy ? null : () => _adjust(product),
                                        child: const Text('Ajuster'),
                                      ),
                                      const SizedBox(width: 6),
                                      TextButton(
                                        onPressed: _busy ? null : () => _history(product),
                                        child: const Text('Historique'),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
        ),
      ],
    );
  }
}

class _StockAdjustment {
  const _StockAdjustment(this.delta, this.reason);

  final int delta;
  final String reason;
}

class _StockAdjustmentDialog extends StatefulWidget {
  const _StockAdjustmentDialog({required this.product});

  final ManagerProduct product;

  @override
  State<_StockAdjustmentDialog> createState() => _StockAdjustmentDialogState();
}

class _StockAdjustmentDialogState extends State<_StockAdjustmentDialog> {
  final _delta = TextEditingController();
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _delta.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _save() {
    final delta = int.tryParse(_delta.text.trim());
    final reason = _reason.text.trim();
    if (delta == null || delta == 0 || reason.isEmpty) {
      setState(() => _error = 'Indiquez un écart non nul et un motif.');
      return;
    }
    Navigator.of(context).pop(_StockAdjustment(delta, reason));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Ajuster · ${widget.product.name}'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Stock actuel : ${widget.product.stockQuantity}'),
            const SizedBox(height: 12),
            TextField(
              controller: _delta,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              decoration: const InputDecoration(
                labelText: 'Écart',
                helperText: 'Exemple : -2 pour une casse, +10 pour une réception',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              decoration: const InputDecoration(labelText: 'Motif'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: DesignTokens.statusDanger,
                    ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(onPressed: _save, child: const Text('Appliquer')),
      ],
    );
  }
}

class _MovementRow extends StatelessWidget {
  const _MovementRow({required this.movement});

  final ManagerStockMovement movement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final positive = movement.quantityDelta > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 54,
            child: Text(
              '${positive ? '+' : ''}${movement.quantityDelta}',
              style: context.syncText.priceTag.copyWith(
                color: positive ? DesignTokens.statusSuccess : DesignTokens.statusDanger,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(movement.movementType, style: theme.textTheme.bodyMedium),
                if (movement.reason != null)
                  Text(movement.reason!, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          Text(
            formatFrenchDateTime(movement.createdAt),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
