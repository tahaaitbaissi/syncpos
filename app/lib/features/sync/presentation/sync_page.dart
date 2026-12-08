import 'package:flutter/material.dart';

import '../../../components/ui/primitives.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/money_format.dart';
import '../../../data/local/app_database.dart';
import '../application/batch_sync_service.dart';

/// Sync queue inspector: pending count, failed sales and manual retry.
class SyncPage extends StatefulWidget {
  const SyncPage({
    super.key,
    required this.saleDao,
    required this.syncService,
    this.onQueueChanged,
    this.allowCancel = false,
  });

  final LocalSaleDao? saleDao;
  final BatchSyncService? syncService;
  final VoidCallback? onQueueChanged;
  final bool allowCancel;

  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  var _loading = true;
  var _busy = false;
  var _pendingCount = 0;
  var _failed = <LocalTransaction>[];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final saleDao = widget.saleDao;
    if (saleDao == null) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }
    final pending = await saleDao.pendingCount();
    final failed = await saleDao.failedTransactions();
    if (!mounted) {
      return;
    }
    setState(() {
      _pendingCount = pending;
      _failed = failed;
      _loading = false;
    });
    widget.onQueueChanged?.call();
  }

  Future<void> _syncNow() async {
    final syncService = widget.syncService;
    if (syncService == null || _busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await syncService.syncPending();
      await _refresh();
      if (!mounted) {
        return;
      }
      final message = result.message ??
          (result.sent == 0
              ? 'Aucune vente en attente.'
              : 'Synchronisation terminée.');
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _retry(LocalTransaction transaction) async {
    final saleDao = widget.saleDao;
    if (saleDao == null || _busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await saleDao.retryFailed(transaction.uuid);
      final syncService = widget.syncService;
      if (syncService != null) {
        await syncService.syncPending();
      }
      await _refresh();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Nouvelle tentative lancée.')),
        );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _cancel(LocalTransaction transaction) async {
    final saleDao = widget.saleDao;
    if (saleDao == null || _busy) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Annuler cette vente ?'),
        content: const Text(
          'Le stock local sera recrédité. La vente ne sera pas envoyée au serveur.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Conserver'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Annuler la vente'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await saleDao.cancelFailed(transaction.uuid, DateTime.now());
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('Vente annulée.')));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Synchronisation',
          description: 'File locale, erreurs et reprise des ventes.',
          actions: [
            FilledButton.icon(
              onPressed: _busy || widget.syncService == null ? null : _syncNow,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync, size: 18),
              label: Text(_busy ? 'Synchronisation…' : 'Synchroniser maintenant'),
            ),
          ],
        ),
        const SizedBox(height: DesignTokens.gridGap),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                title: 'État de la file',
                subtitle: 'Ventes enregistrées sur cette caisse',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusPill(
                    label: '$_pendingCount en attente',
                    tone: _pendingCount == 0
                        ? MetricTone.success
                        : MetricTone.warning,
                  ),
                  StatusPill(
                    label: '${_failed.length} en échec',
                    tone: _failed.isEmpty ? MetricTone.neutral : MetricTone.danger,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Une vente en échec reste sur ce poste. Le stock local a déjà été décrémenté ; un responsable doit décider de la suite.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: DesignTokens.gridGap),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                title: 'Ventes en échec',
                subtitle: _failed.isEmpty
                    ? 'Aucune action requise'
                    : 'Réessayez après avoir vérifié le stock ou le produit',
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (_failed.isEmpty)
                const EmptyState(
                  icon: Icons.check_circle_outline,
                  title: 'Aucune vente en échec',
                  message: 'Les ventes en attente seront envoyées automatiquement.',
                )
              else
                for (var index = 0; index < _failed.length; index++) ...[
                  if (index > 0) const Divider(),
                  _FailedSaleRow(
                    transaction: _failed[index],
                    busy: _busy,
                    allowCancel: widget.allowCancel,
                    onRetry: () => _retry(_failed[index]),
                    onCancel: () => _cancel(_failed[index]),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FailedSaleRow extends StatelessWidget {
  const _FailedSaleRow({
    required this.transaction,
    required this.busy,
    required this.allowCancel,
    required this.onRetry,
    required this.onCancel,
  });

  final LocalTransaction transaction;
  final bool busy;
  final bool allowCancel;
  final VoidCallback onRetry;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  transaction.uuid,
                  style: context.syncText.barcode.copyWith(
                    color: DesignTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatFrenchDateTime(transaction.clientCreatedAt)} · ${formatMad(transaction.totalCents)}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  transaction.lastError ?? 'Motif non disponible.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: DesignTokens.statusDanger,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tentatives : ${transaction.attemptCount}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: busy ? null : onRetry,
                child: const Text('Réessayer'),
              ),
              if (allowCancel) ...[
                const SizedBox(height: 6),
                TextButton(
                  onPressed: busy ? null : onCancel,
                  child: const Text('Annuler'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
