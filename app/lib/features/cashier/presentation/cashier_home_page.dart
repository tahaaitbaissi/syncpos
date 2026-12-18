import 'package:flutter/material.dart';

import '../../../components/layout/app_shell.dart';
import '../../../components/shared/coming_soon_page.dart';
import '../../../components/ui/primitives.dart';
import '../../../core/network/server_reachability.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/money_format.dart';
import '../../../data/local/app_database.dart';
import '../../auth/domain/session_user.dart';
import '../../catalogue/data/catalogue_remote.dart';
import '../../catalogue/data/catalogue_repository.dart';
import '../../sale/presentation/sale_page.dart';
import '../../sync/application/batch_sync_service.dart';
import '../../sync/presentation/sync_page.dart';
import 'sales_history_page.dart';

/// Cashier shell and dashboard.
class CashierHomePage extends StatefulWidget {
  const CashierHomePage({
    super.key,
    required this.user,
    required this.onLogout,
    this.reachability,
    this.catalogue,
    this.catalogueRepository,
    this.saleDao,
    this.syncService,
  });

  final SessionUser user;
  final Future<void> Function() onLogout;
  final ServerReachability? reachability;
  final CatalogueRemote? catalogue;
  final CatalogueRepository? catalogueRepository;
  final LocalSaleDao? saleDao;
  final BatchSyncService? syncService;

  @override
  State<CashierHomePage> createState() => _CashierHomePageState();
}

class _CashierHomePageState extends State<CashierHomePage> {
  final _selected = ValueNotifier<int>(0);
  var _pendingCount = 0;
  var _failedCount = 0;
  var _syncing = false;
  var _syncState = SyncBadgeState.offline;
  var _todayTransactions = <LocalTransaction>[];
  String? _salesLoadError;

  @override
  void initState() {
    super.initState();
    _selected.addListener(_onDestinationChanged);
    _refreshPendingCount();
  }

  @override
  void dispose() {
    _selected.removeListener(_onDestinationChanged);
    _selected.dispose();
    super.dispose();
  }

  void _onDestinationChanged() {
    if (_selected.value == 0) {
      _refreshPendingCount();
    }
  }

  Future<void> _refreshPendingCount() async {
    final saleDao = widget.saleDao;
    if (saleDao == null) {
      return;
    }
    final pending = await saleDao.pendingCount();
    final failed = await saleDao.failedCount();
    final backendStatus = await widget.reachability?.check();
    List<LocalTransaction>? recent;
    String? salesError;
    try {
      recent = await saleDao.recentTransactions();
    } catch (_) {
      salesError = 'Les chiffres du jour sont temporairement indisponibles.';
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _pendingCount = pending;
      _failedCount = failed;
      if (recent != null) {
        final now = DateTime.now();
        _todayTransactions = recent
            .where((transaction) {
              final date = transaction.clientCreatedAt.toLocal();
              return date.year == now.year &&
                  date.month == now.month &&
                  date.day == now.day;
            })
            .toList(growable: false);
      }
      _salesLoadError = salesError;
      if (!_syncing) {
        if (failed > 0) {
          _syncState = SyncBadgeState.failed;
        } else if (pending > 0 ||
            (backendStatus != null &&
                backendStatus != BackendStatus.reachable)) {
          _syncState = SyncBadgeState.offline;
        } else if (backendStatus == BackendStatus.reachable) {
          _syncState = SyncBadgeState.online;
        }
      }
    });
  }

  Future<void> _openSale() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => SalePage(
          user: widget.user,
          onLogout: widget.onLogout,
          catalogue: widget.catalogue,
          catalogueRepository: widget.catalogueRepository,
          saleDao: widget.saleDao,
          syncState: _syncState,
          pendingSyncCount: _pendingCount,
        ),
      ),
    );
    await _refreshPendingCount();
  }

  void _openSyncPage() {
    _selected.value = 2;
  }

  Future<void> _syncNow() async {
    final syncService = widget.syncService;
    if (syncService == null || _syncing) {
      return;
    }
    setState(() {
      _syncing = true;
      _syncState = SyncBadgeState.syncing;
    });
    try {
      final result = await syncService.syncPending();
      final pending = await widget.saleDao?.pendingCount() ?? _pendingCount;
      final failed = await widget.saleDao?.failedCount() ?? _failedCount;
      if (!mounted) {
        return;
      }
      setState(() {
        _pendingCount = pending;
        _failedCount = failed;
        _syncing = false;
        _syncState = result.paused || result.retry > 0 || failed > 0
            ? SyncBadgeState.failed
            : pending == 0
            ? SyncBadgeState.online
            : SyncBadgeState.offline;
      });
      final message =
          result.message ??
          (result.sent == 0
              ? 'Aucune vente en attente.'
              : 'Synchronisation terminée.');
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _syncing = false;
        _syncState = SyncBadgeState.failed;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Synchronisation impossible. Réessayez.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      user: widget.user,
      onLogout: widget.onLogout,
      selectedIndex: _selected,
      syncState: _syncState,
      pendingSyncCount: _pendingCount,
      onSyncTap: _openSyncPage,
      destinations: [
        ShellDestination(
          label: 'Tableau de bord',
          icon: Icons.space_dashboard_outlined,
          builder: (context) => _CashierDashboard(
            user: widget.user,
            pendingCount: _pendingCount,
            todayTransactions: _todayTransactions,
            salesLoadError: _salesLoadError,
            syncing: _syncing,
            onNewSale: _openSale,
            onSync: _syncNow,
            onCatalogue: () => _selected.value = 3,
            onHistory: () => _selected.value = 1,
          ),
        ),
        ShellDestination(
          label: 'Ventes',
          icon: Icons.receipt_long_outlined,
          builder: (context) => SalesHistoryPage(saleDao: widget.saleDao),
        ),
        ShellDestination(
          label: 'Synchronisation',
          icon: Icons.sync_outlined,
          builder: (context) => SyncPage(
            saleDao: widget.saleDao,
            syncService: widget.syncService,
            onQueueChanged: _refreshPendingCount,
          ),
        ),
        ShellDestination(
          label: 'Catalogue',
          icon: Icons.inventory_2_outlined,
          builder: (context) => const ComingSoonPage(
            eyebrow: 'Produits',
            title: 'Catalogue',
            description:
                'Recherchez les produits disponibles pour la vente hors ligne.',
            icon: Icons.inventory_2_outlined,
          ),
        ),
      ],
    );
  }
}

class _CashierDashboard extends StatelessWidget {
  const _CashierDashboard({
    required this.user,
    required this.pendingCount,
    required this.todayTransactions,
    required this.salesLoadError,
    required this.syncing,
    required this.onNewSale,
    required this.onSync,
    required this.onCatalogue,
    required this.onHistory,
  });

  final SessionUser user;
  final int pendingCount;
  final List<LocalTransaction> todayTransactions;
  final String? salesLoadError;
  final bool syncing;
  final VoidCallback onNewSale;
  final VoidCallback onSync;
  final VoidCallback onCatalogue;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final firstName = user.fullName.split(' ').first;
    final completed = todayTransactions
        .where((transaction) => transaction.status != 'CANCELLED')
        .toList(growable: false);
    final totalCents = completed.fold<int>(
      0,
      (sum, transaction) => sum + transaction.totalCents,
    );
    final cashCents = completed
        .where(
          (transaction) => transaction.paymentMethod.toUpperCase() == 'CASH',
        )
        .fold<int>(0, (sum, transaction) => sum + transaction.totalCents);
    final cardCents = completed
        .where(
          (transaction) => transaction.paymentMethod.toUpperCase() == 'CARD',
        )
        .fold<int>(0, (sum, transaction) => sum + transaction.totalCents);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Bonjour, $firstName',
          description: '${formatFrenchDate(DateTime.now())} · Caisse locale',
          actions: [
            FilledButton.icon(
              onPressed: onNewSale,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Nouvelle vente'),
            ),
            OutlinedButton.icon(
              onPressed: syncing ? null : onSync,
              icon: syncing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync, size: 18),
              label: Text(syncing ? 'Synchronisation…' : 'Synchroniser'),
            ),
          ],
        ),
        const SizedBox(height: DesignTokens.gridGap),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final cardWidth = width >= 720
                ? (width - 32) / 3
                : width >= 600
                ? (width - 16) / 2
                : width;
            return Wrap(
              spacing: DesignTokens.gridGap,
              runSpacing: DesignTokens.gridGap,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: MetricCard(
                    label: 'Ventes du jour',
                    value: formatMad(totalCents),
                    caption:
                        '${completed.length} vente${completed.length == 1 ? '' : 's'} encaissée${completed.length == 1 ? '' : 's'}',
                    tone: MetricTone.success,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: MetricCard(
                    label: 'En attente de sync',
                    value: '$pendingCount',
                    caption: pendingCount == 0
                        ? 'File locale vide'
                        : 'Vente${pendingCount > 1 ? 's' : ''} à envoyer',
                    tone: pendingCount == 0
                        ? MetricTone.success
                        : MetricTone.warning,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: MetricCard(
                    label: 'Espèces · carte',
                    value: '${formatMad(cashCents)} · ${formatMad(cardCents)}',
                    caption: 'Répartition des paiements du jour',
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: DesignTokens.gridGap),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 680;
            final activity = Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    title: 'Activité récente',
                    subtitle: 'Les ventes de cette caisse',
                    trailing: TextButton(
                      onPressed: onNewSale,
                      child: const Text('Nouvelle vente'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (salesLoadError != null)
                    EmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Activité indisponible',
                      message: salesLoadError!,
                      action: TextButton.icon(
                        onPressed: onHistory,
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: const Text('Ouvrir les ventes'),
                      ),
                    )
                  else if (completed.isEmpty)
                    EmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'Aucune vente aujourd’hui',
                      message: 'Les ventes enregistrées sur cette caisse apparaîtront ici.',
                      action: TextButton(
                        onPressed: onNewSale,
                        child: const Text('Ouvrir la caisse'),
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (final transaction in completed.take(5))
                          _RecentSaleRow(transaction: transaction),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: onHistory,
                            icon: const Icon(Icons.arrow_forward, size: 16),
                            label: const Text('Historique complet'),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            );
            final state = Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(
                    title: 'État de la caisse',
                    subtitle: 'Session et synchronisation',
                  ),
                  const SizedBox(height: 12),
                  const Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      StatusPill(
                        label: 'Session active',
                        tone: MetricTone.success,
                      ),
                      StatusPill(label: 'Mode local'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Divider(),
                  InfoRow(label: 'Utilisateur', value: user.fullName),
                  const InfoRow(label: 'Rôle', value: 'Caissier'),
                  const InfoRow(label: 'Dernière synchronisation', value: '—'),
                  const InfoRow(label: 'Version', value: '0.1.0'),
                  const SizedBox(height: 8),
                  Text(
                    'La vente continue hors ligne. La synchronisation reprendra dès que la connexion sera disponible.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: DesignTokens.textSecondary,
                    ),
                  ),
                ],
              ),
            );

            if (twoColumns) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: activity),
                  const SizedBox(width: DesignTokens.gridGap),
                  Expanded(flex: 2, child: state),
                ],
              );
            }
            return Column(
              children: [
                activity,
                const SizedBox(height: DesignTokens.gridGap),
                state,
              ],
            );
          },
        ),
      ],
    );
  }
}

class _RecentSaleRow extends StatelessWidget {
  const _RecentSaleRow({required this.transaction});

  final LocalTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = transaction.clientCreatedAt.toLocal();
    final timestamp =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    final method = switch (transaction.paymentMethod.toUpperCase()) {
      'CASH' => 'Espèces',
      'CARD' => 'Carte bancaire',
      _ => 'Autre',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: DesignTokens.bgSurfaceMuted,
              borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              size: 19,
              color: DesignTokens.accentPrimary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  method,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '$timestamp · ${transaction.uuid.substring(0, 8).toUpperCase()}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Text(
            formatMad(transaction.totalCents),
            style: context.syncText.priceTag,
          ),
        ],
      ),
    );
  }
}
