import 'package:flutter/material.dart';

import '../../../components/layout/app_shell.dart';
import '../../../components/shared/coming_soon_page.dart';
import '../../../components/ui/primitives.dart';
import '../../../core/network/server_reachability.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../data/local/app_database.dart';
import '../../auth/domain/session_user.dart';
import '../../catalogue/data/catalogue_remote.dart';
import '../../catalogue/data/catalogue_repository.dart';
import '../../sale/presentation/sale_page.dart';
import '../../sync/application/batch_sync_service.dart';
import '../../sync/presentation/sync_page.dart';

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
    if (!mounted) {
      return;
    }
    setState(() {
      _pendingCount = pending;
      _failedCount = failed;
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
            syncing: _syncing,
            onNewSale: _openSale,
            onSync: _syncNow,
            onCatalogue: () => _selected.value = 3,
          ),
        ),
        ShellDestination(
          label: 'Ventes',
          icon: Icons.receipt_long_outlined,
          builder: (context) => const ComingSoonPage(
            eyebrow: 'Caisse',
            title: 'Ventes',
            description: 'Consultez et reprenez les ventes enregistrées sur cette caisse.',
            icon: Icons.receipt_long_outlined,
          ),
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
    required this.syncing,
    required this.onNewSale,
    required this.onSync,
    required this.onCatalogue,
  });

  final SessionUser user;
  final int pendingCount;
  final bool syncing;
  final VoidCallback onNewSale;
  final VoidCallback onSync;
  final VoidCallback onCatalogue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final firstName = user.fullName.split(' ').first;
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
                  child: const MetricCard(
                    label: 'Ventes du jour',
                    value: '0,00 MAD',
                    caption: 'Aucune vente enregistrée',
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
                  child: const MetricCard(
                    label: 'Stock faible',
                    value: '—',
                    caption: 'Catalogue non synchronisé',
                    tone: MetricTone.warning,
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
                  EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Aucune vente aujourd’hui',
                    message: 'Les ventes enregistrées localement apparaîtront ici, même sans réseau.',
                    action: TextButton(
                      onPressed: onNewSale,
                      child: const Text('Ouvrir la caisse'),
                    ),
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
