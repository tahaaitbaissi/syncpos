import 'package:flutter/material.dart';

import '../../../components/layout/app_shell.dart';
import '../../../components/ui/primitives.dart';
import '../../../core/network/server_reachability.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../data/local/app_database.dart';
import '../../auth/domain/session_user.dart';
import '../../sync/application/batch_sync_service.dart';
import '../../sync/presentation/sync_page.dart';
import '../data/manager_repository.dart';
import '../data/report_repository.dart';
import 'continuity_page.dart';
import 'manager_catalogue_page.dart';
import 'manager_reports_page.dart';
import 'manager_stock_page.dart';
import 'replenishment_page.dart';

/// Manager shell and dashboard.
class ManagerHomePage extends StatefulWidget {
  const ManagerHomePage({
    super.key,
    required this.user,
    required this.onLogout,
    this.reachability,
    this.managerRepository,
    this.reportRepository,
    this.saleDao,
    this.syncService,
  });

  final SessionUser user;
  final Future<void> Function() onLogout;
  final ServerReachability? reachability;
  final ManagerRepository? managerRepository;
  final ReportRepository? reportRepository;
  final LocalSaleDao? saleDao;
  final BatchSyncService? syncService;

  @override
  State<ManagerHomePage> createState() => _ManagerHomePageState();
}

class _ManagerHomePageState extends State<ManagerHomePage> {
  final _selected = ValueNotifier<int>(0);
  var _pendingCount = 0;
  var _syncState = SyncBadgeState.offline;

  @override
  void initState() {
    super.initState();
    _selected.addListener(_onDestinationChanged);
    _refreshSync();
  }

  @override
  void dispose() {
    _selected.removeListener(_onDestinationChanged);
    _selected.dispose();
    super.dispose();
  }

  void _onDestinationChanged() {
    if (_selected.value == 0) {
      _refreshSync();
    }
  }

  Future<void> _refreshSync() async {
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
      if (failed > 0) {
        _syncState = SyncBadgeState.failed;
      } else if (pending > 0 ||
          (backendStatus != null && backendStatus != BackendStatus.reachable)) {
        _syncState = SyncBadgeState.offline;
      } else if (backendStatus == BackendStatus.reachable) {
        _syncState = SyncBadgeState.online;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      user: widget.user,
      onLogout: widget.onLogout,
      selectedIndex: _selected,
      syncState: _syncState,
      pendingSyncCount: _pendingCount,
      onSyncTap: () => _selected.value = 5,
      destinations: [
        ShellDestination(
          label: 'Tableau de bord',
          icon: Icons.space_dashboard_outlined,
          builder: (context) => _ManagerDashboard(
            user: widget.user,
            onCatalogue: () => _selected.value = 1,
            onStock: () => _selected.value = 2,
            onReports: () => _selected.value = 3,
            onReplenishment: () => _selected.value = 4,
            onContinuity: () {
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (context) => ContinuityPage(
                    reportRepository: widget.reportRepository,
                    saleDao: widget.saleDao,
                    syncService: widget.syncService,
                  ),
                ),
              );
            },
          ),
        ),
        ShellDestination(
          label: 'Catalogue',
          icon: Icons.category_outlined,
          builder: (context) =>
              ManagerCataloguePage(repository: widget.managerRepository),
        ),
        ShellDestination(
          label: 'Stock',
          icon: Icons.inventory_outlined,
          builder: (context) =>
              ManagerStockPage(repository: widget.managerRepository),
        ),
        ShellDestination(
          label: 'Rapports',
          icon: Icons.bar_chart_outlined,
          builder: (context) =>
              ManagerReportsPage(repository: widget.reportRepository),
        ),
        ShellDestination(
          label: 'Réassort',
          icon: Icons.auto_awesome_outlined,
          builder: (context) =>
              ReplenishmentPage(repository: widget.reportRepository),
        ),
        ShellDestination(
          label: 'Échecs',
          icon: Icons.sync_problem_outlined,
          builder: (context) => SyncPage(
            saleDao: widget.saleDao,
            syncService: widget.syncService,
            allowCancel: true,
            onQueueChanged: _refreshSync,
          ),
        ),
      ],
    );
  }
}

class _ManagerDashboard extends StatelessWidget {
  const _ManagerDashboard({
    required this.user,
    required this.onCatalogue,
    required this.onStock,
    required this.onReports,
    required this.onReplenishment,
    required this.onContinuity,
  });

  final SessionUser user;
  final VoidCallback onCatalogue;
  final VoidCallback onStock;
  final VoidCallback onReports;
  final VoidCallback onReplenishment;
  final VoidCallback onContinuity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final firstName = user.fullName.split(' ').first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Bonjour, $firstName',
          description: '${formatFrenchDate(DateTime.now())} · Vue d’ensemble',
          actions: [
            FilledButton.icon(
              onPressed: onCatalogue,
              icon: const Icon(Icons.category_outlined, size: 18),
              label: const Text('Gérer le catalogue'),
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
                    label: 'Produits actifs',
                    value: '—',
                    caption: 'Catalogue à synchroniser',
                    tone: MetricTone.warning,
                  ),
                ),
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
                  child: const MetricCard(
                    label: 'Alertes stock',
                    value: '—',
                    caption: 'Aucune donnée de stock',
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
                  const SectionHeader(
                    title: 'Activité récente',
                    subtitle: 'Ventes, stock et catalogue',
                  ),
                  const SizedBox(height: 6),
                  EmptyState(
                    icon: Icons.insights_outlined,
                    title: 'Aucune activité enregistrée',
                    message: 'Les mouvements de vente et de stock apparaîtront ici après la synchronisation.',
                    action: TextButton(
                      onPressed: onReports,
                      child: const Text('Voir les rapports'),
                    ),
                  ),
                ],
              ),
            );
            final shortcuts = Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(
                    title: 'Accès rapide',
                    subtitle: 'Actions de gestion',
                  ),
                  const SizedBox(height: 12),
                  _ShortcutRow(
                    icon: Icons.category_outlined,
                    title: 'Catalogue',
                    subtitle: 'Produits, catégories et prix',
                    onTap: onCatalogue,
                  ),
                  const Divider(),
                  _ShortcutRow(
                    icon: Icons.inventory_outlined,
                    title: 'Stock',
                    subtitle: 'Niveaux et ajustements',
                    onTap: onStock,
                  ),
                  const Divider(),
                  _ShortcutRow(
                    icon: Icons.bar_chart_outlined,
                    title: 'Rapports',
                    subtitle: 'Ventes et mouvements',
                    onTap: onReports,
                  ),
                  const Divider(),
                  _ShortcutRow(
                    icon: Icons.auto_awesome_outlined,
                    title: 'Réassort intelligent',
                    subtitle: 'Anticiper les ruptures et préparer une commande',
                    onTap: onReplenishment,
                  ),
                  const Divider(),
                  _ShortcutRow(
                    icon: Icons.health_and_safety_outlined,
                    title: 'Santé & continuité',
                    subtitle:
                        'Diagnostiquer le backend et la caisse hors ligne',
                    onTap: onContinuity,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Le catalogue local est prêt ; sa synchronisation sera activée avec l’écran catalogue.',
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
                  Expanded(flex: 2, child: shortcuts),
                ],
              );
            }
            return Column(
              children: [
                activity,
                const SizedBox(height: DesignTokens.gridGap),
                shortcuts,
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 19, color: DesignTokens.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 2),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: DesignTokens.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
