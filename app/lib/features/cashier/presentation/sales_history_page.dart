import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../components/ui/primitives.dart';
import '../../../components/ui/qr_code.dart';
import '../../../core/qr/qr_payload.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/money_format.dart';
import '../../../data/local/app_database.dart';

enum _HistoryFilter { all, pending, synced, failed, cancelled }

/// Searchable local history of sales and their receipts.
class SalesHistoryPage extends StatefulWidget {
  const SalesHistoryPage({super.key, required this.saleDao});

  final LocalSaleDao? saleDao;

  @override
  State<SalesHistoryPage> createState() => _SalesHistoryPageState();
}

class _SalesHistoryPageState extends State<SalesHistoryPage> {
  var _loading = true;
  String? _error;
  String _query = '';
  _HistoryFilter _filter = _HistoryFilter.all;
  var _transactions = <LocalTransaction>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final dao = widget.saleDao;
    if (dao == null) {
      setState(() {
        _loading = false;
        _error = 'La base locale n’est pas disponible sur ce poste.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final transactions = await dao.recentTransactions();
      if (!mounted) return;
      setState(() {
        _transactions = transactions;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de lire l’historique local.';
      });
    }
  }

  List<LocalTransaction> get _visibleTransactions {
    final status = switch (_filter) {
      _HistoryFilter.all => null,
      _HistoryFilter.pending => 'PENDING',
      _HistoryFilter.synced => 'SYNCED',
      _HistoryFilter.failed => 'FAILED',
      _HistoryFilter.cancelled => 'CANCELLED',
    };
    final needle = _query.trim().toLowerCase();
    return _transactions
        .where((transaction) {
          final matchesStatus = status == null || transaction.status == status;
          final matchesQuery =
              needle.isEmpty ||
              transaction.uuid.toLowerCase().contains(needle) ||
              _paymentLabel(transaction.paymentMethod)
                  .toLowerCase()
                  .contains(needle);
          return matchesStatus && matchesQuery;
        })
        .toList(growable: false);
  }

  Future<void> _showReceipt(LocalTransaction transaction) async {
    final dao = widget.saleDao;
    if (dao == null) return;

    try {
      final lines = await dao.linesFor(transaction.uuid);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _ReceiptDialog(
          transaction: transaction,
          lines: lines,
          onCopyReference: () => _copyReference(transaction.uuid),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Impossible d’ouvrir ce reçu.')),
        );
    }
  }

  Future<void> _copyReference(String uuid) async {
    try {
      await Clipboard.setData(ClipboardData(text: uuid));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Référence copiée.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Presse-papiers indisponible.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final transactions = _visibleTransactions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Historique des ventes',
          description: 'Retrouvez les ventes et leurs reçus enregistrés sur cette caisse, même hors ligne.',
          actions: [
            OutlinedButton.icon(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Actualiser'),
            ),
          ],
        ),
        const SizedBox(height: DesignTokens.gridGap),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Rechercher par référence ou paiement',
            border: OutlineInputBorder(),
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final filter in _HistoryFilter.values)
              ChoiceChip(
                label: Text(_filterLabel(filter)),
                selected: _filter == filter,
                onSelected: (_) => setState(() => _filter = filter),
              ),
          ],
        ),
        const SizedBox(height: DesignTokens.gridGap),
        if (_error != null)
          Panel(
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline,
                  color: DesignTokens.statusDanger,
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
              padding: EdgeInsets.all(26),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          )
        else if (_transactions.isEmpty)
          const Panel(
            child: EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Aucune vente enregistrée',
              message: 'Les ventes confirmées apparaîtront ici, y compris celles en attente de synchronisation.',
            ),
          )
        else if (transactions.isEmpty)
          const Panel(
            child: EmptyState(
              icon: Icons.search_off_outlined,
              title: 'Aucun résultat',
              message: 'Modifiez le filtre ou la recherche.',
            ),
          )
        else ...[
          SectionHeader(
            title: '${transactions.length} vente(s)',
            subtitle:
                'Les ${_transactions.length} ventes les plus récentes sont conservées localement.',
          ),
          const SizedBox(height: 8),
          for (final transaction in transactions)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SaleHistoryTile(
                transaction: transaction,
                onTap: () => _showReceipt(transaction),
              ),
            ),
        ],
      ],
    );
  }
}

class _SaleHistoryTile extends StatelessWidget {
  const _SaleHistoryTile({required this.transaction, required this.onTap});

  final LocalTransaction transaction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (status, tone) = _statusPresentation(transaction.status);
    return Panel(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.cardPadding),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final info = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Vente ${_shortReference(transaction.uuid)}',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      StatusPill(label: status, tone: tone),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${formatFrenchDateTime(transaction.clientCreatedAt)} · ${_paymentLabel(transaction.paymentMethod)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              );
              final total = Text(
                formatMad(transaction.totalCents),
                style: context.syncText.priceTag,
              );
              if (constraints.maxWidth < 440) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [info, const SizedBox(height: 12), total],
                );
              }
              return Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: 12),
                  total,
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.chevron_right,
                    color: DesignTokens.textSecondary,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ReceiptDialog extends StatelessWidget {
  const _ReceiptDialog({
    required this.transaction,
    required this.lines,
    required this.onCopyReference,
  });

  final LocalTransaction transaction;
  final List<LocalTransactionLine> lines;
  final VoidCallback onCopyReference;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (status, tone) = _statusPresentation(transaction.status);
    return AlertDialog(
      title: Row(
        children: [
          const Expanded(child: Text('Reçu de vente')),
          StatusPill(label: status, tone: tone),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                formatFrenchDateTime(transaction.clientCreatedAt),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              SelectableText(
                transaction.uuid,
                textAlign: TextAlign.center,
                style: context.syncText.barcode.copyWith(
                  color: DesignTokens.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: SyncPosQrCode(
                  data: saleReceiptQrPayload(transaction.uuid),
                  semanticsLabel: 'QR code du reçu ${transaction.uuid}',
                  size: 120,
                ),
              ),
              const Divider(height: 24),
              if (lines.isEmpty)
                const Text('Détail des articles indisponible.')
              else
                for (final line in lines) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                line.productName,
                                style: theme.textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${line.quantity} × ${formatMad(line.unitPriceCents)}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          formatMad(line.lineTotalCents),
                          style: context.syncText.priceTag,
                        ),
                      ],
                    ),
                  ),
                ],
              const Divider(height: 24),
              if (transaction.globalDiscountCents > 0)
                _ReceiptAmountRow(
                  label: 'Remise globale',
                  value: '− ${formatMad(transaction.globalDiscountCents)}',
                ),
              _ReceiptAmountRow(
                label: 'Total encaissé',
                value: formatMad(transaction.totalCents),
                strong: true,
              ),
              const SizedBox(height: 4),
              _ReceiptAmountRow(
                label: 'Paiement',
                value: _paymentLabel(transaction.paymentMethod),
              ),
              if (transaction.lastError != null) ...[
                const SizedBox(height: 12),
                Text('Dernier message', style: theme.textTheme.labelMedium),
                const SizedBox(height: 3),
                Text(transaction.lastError!, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: onCopyReference,
          icon: const Icon(Icons.content_copy_outlined, size: 18),
          label: const Text('Copier la référence'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}

class _ReceiptAmountRow extends StatelessWidget {
  const _ReceiptAmountRow({
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final style = strong
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: strong ? context.syncText.priceTag : style),
        ],
      ),
    );
  }
}

String _filterLabel(_HistoryFilter filter) => switch (filter) {
  _HistoryFilter.all => 'Toutes',
  _HistoryFilter.pending => 'En attente',
  _HistoryFilter.synced => 'Synchronisées',
  _HistoryFilter.failed => 'En échec',
  _HistoryFilter.cancelled => 'Annulées',
};

String _paymentLabel(String method) => switch (method.toUpperCase()) {
  'CASH' => 'Espèces',
  'CARD' => 'Carte bancaire',
  'OTHER' => 'Autre',
  _ => method,
};

String _shortReference(String uuid) =>
    uuid.length > 8 ? uuid.substring(0, 8) : uuid;

(String, MetricTone) _statusPresentation(String status) => switch (status) {
  'SYNCED' => ('Synchronisée', MetricTone.success),
  'PENDING' => ('En attente', MetricTone.warning),
  'FAILED' => ('En échec', MetricTone.danger),
  'CANCELLED' => ('Annulée', MetricTone.neutral),
  _ => (status, MetricTone.neutral),
};
