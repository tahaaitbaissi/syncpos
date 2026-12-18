import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../components/ui/primitives.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../data/local/app_database.dart';
import '../../sync/application/batch_sync_service.dart';
import '../data/report_repository.dart';

/// Operational diagnostics for backend access and offline data continuity.
class ContinuityPage extends StatefulWidget {
  const ContinuityPage({
    super.key,
    required this.reportRepository,
    required this.saleDao,
    required this.syncService,
  });

  final ReportRepository? reportRepository;
  final LocalSaleDao? saleDao;
  final BatchSyncService? syncService;

  @override
  State<ContinuityPage> createState() => _ContinuityPageState();
}

class _ContinuityPageState extends State<ContinuityPage> {
  var _checking = false;
  var _syncing = false;
  bool? _backendOnline;
  bool? _databaseHealthy;
  String? _backendMessage;
  String? _databaseMessage;
  int? _latencyMilliseconds;
  int? _catalogueCount;
  int? _pendingCount;
  int? _failedCount;
  int? _queueCount;
  DateTime? _lastCheck;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    await Future.wait([_checkBackend(), _checkLocalQueue()]);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _lastCheck = DateTime.now();
    });
  }

  Future<void> _checkBackend() async {
    final repository = widget.reportRepository;
    if (repository == null) {
      if (!mounted) return;
      setState(() {
        _backendOnline = false;
        _backendMessage = 'Le service de rapports n’est pas configuré.';
        _latencyMilliseconds = null;
        _catalogueCount = null;
      });
      return;
    }

    final stopwatch = Stopwatch()..start();
    try {
      final products = await repository.fetchStock().timeout(
        const Duration(seconds: 8),
      );
      stopwatch.stop();
      if (!mounted) return;
      setState(() {
        _backendOnline = true;
        _backendMessage = 'API accessible et authentifiée.';
        _latencyMilliseconds = stopwatch.elapsedMilliseconds;
        _catalogueCount = products.length;
      });
    } catch (_) {
      stopwatch.stop();
      if (!mounted) return;
      setState(() {
        _backendOnline = false;
        _backendMessage =
            'Aucune réponse valide en 8 secondes. Vérifiez le réseau et l’API.';
        _latencyMilliseconds = stopwatch.elapsedMilliseconds;
        _catalogueCount = null;
      });
    }
  }

  Future<void> _checkLocalQueue() async {
    final saleDao = widget.saleDao;
    if (saleDao == null) {
      if (!mounted) return;
      setState(() {
        _databaseHealthy = false;
        _databaseMessage = 'Base locale indisponible dans cette session.';
        _pendingCount = null;
        _failedCount = null;
        _queueCount = null;
      });
      return;
    }

    try {
      final pending = await saleDao.pendingCount();
      final failed = await saleDao.failedCount();
      final queue = await saleDao.pendingQueue();
      final consistent = queue.length == pending + failed;
      if (!mounted) return;
      setState(() {
        _databaseHealthy = consistent;
        _databaseMessage = consistent ? 'Base locale lisible; file cohérente.' : 'Écart entre les ventes et la file locale. Exportez le diagnostic.';
        _pendingCount = pending;
        _failedCount = failed;
        _queueCount = queue.length;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _databaseHealthy = false;
        _databaseMessage = 'Lecture de la base locale impossible.';
        _pendingCount = null;
        _failedCount = null;
        _queueCount = null;
      });
    }
  }

  Future<void> _syncPending() async {
    final service = widget.syncService;
    final pendingCount = _pendingCount;
    if (service == null ||
        _syncing ||
        _databaseHealthy != true ||
        pendingCount == null ||
        pendingCount == 0) {
      return;
    }

    setState(() => _syncing = true);
    try {
      final result = await service.syncPending();
      if (mounted) {
        final message =
            result.message ??
            (result.sent == 0
                ? 'Aucune vente prête à être envoyée.'
                : 'Tentative de synchronisation terminée.');
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
      await _check();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Synchronisation impossible. Les ventes restent en local.',
              ),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _copyDiagnostic() async {
    final report = [
      'SyncPOS · diagnostic de continuité',
      'Date : ${DateTime.now().toIso8601String()}',
      'API : $_safeApiEndpoint',
      'Identifiant appareil : ${AppConfig.deviceId}',
      'Backend : ${_backendOnline == null
          ? 'non vérifié'
          : _backendOnline!
          ? 'accessible'
          : 'indisponible'}',
      'Latence : ${_latencyMilliseconds == null ? 'inconnue' : '$_latencyMilliseconds ms'}',
      'Produits visibles : ${_catalogueCount ?? 'inconnu'}',
      'Base locale : ${_databaseHealthy == null
          ? 'non vérifiée'
          : _databaseHealthy!
          ? 'cohérente'
          : 'à vérifier'}',
      'File locale : ${_queueCount ?? '?'} entrées · ${_pendingCount ?? '?'} en attente · ${_failedCount ?? '?'} en échec',
      '',
      'Rapport sans jeton de session ni détail de vente.',
    ].join('\n');

    try {
      await Clipboard.setData(ClipboardData(text: report));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Diagnostic copié.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Impossible d’accéder au presse-papiers.'),
          ),
        );
    }
  }

  String get _safeApiEndpoint {
    final endpoint = Uri.tryParse(AppConfig.apiBaseUrl);
    if (endpoint == null) return 'URL non valide';
    return endpoint.replace(userInfo: '', query: '', fragment: '').toString();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Santé & continuité'),
        actions: [
          IconButton(
            tooltip: 'Relancer le diagnostic',
            onPressed: _checking ? null : _check,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(DesignTokens.screenPadding),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PageHeader(
                    title: 'Centre de continuité',
                    description: _lastCheck == null
                        ? 'Vérification du backend et de la file hors ligne…'
                        : 'Dernière vérification · ${formatFrenchDateTime(_lastCheck!)}',
                    actions: [
                      OutlinedButton.icon(
                        onPressed: _checking ? null : _check,
                        icon: _checking
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.health_and_safety_outlined,
                                size: 18,
                              ),
                        label: const Text('Vérifier maintenant'),
                      ),
                    ],
                  ),
                  const SizedBox(height: DesignTokens.gridGap),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth >= 600
                          ? (constraints.maxWidth - DesignTokens.gridGap) / 2
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: DesignTokens.gridGap,
                        runSpacing: DesignTokens.gridGap,
                        children: [
                          SizedBox(
                            width: width,
                            child: _HealthCard(
                              title: 'Backend',
                              icon: Icons.cloud_outlined,
                              healthy: _backendOnline,
                              message:
                                  _backendMessage ??
                                  'En attente du diagnostic.',
                              detail: [
                                if (_latencyMilliseconds != null)
                                  'Réponse en $_latencyMilliseconds ms',
                                if (_catalogueCount != null)
                                  '$_catalogueCount produits visibles',
                                'API $_safeApiEndpoint',
                              ].join(' · '),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: _HealthCard(
                              title: 'Base locale',
                              icon: Icons.storage_outlined,
                              healthy: _databaseHealthy,
                              message:
                                  _databaseMessage ??
                                  'En attente du diagnostic.',
                              detail:
                                  '${_queueCount ?? '—'} entrée(s) · ${_pendingCount ?? '—'} en attente · ${_failedCount ?? '—'} en échec',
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
                        const SectionHeader(
                          title: 'Actions de continuité',
                          subtitle: 'Les ventes restent conservées sur cette caisse pendant les incidents réseau.',
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.icon(
                              onPressed:
                                  _syncing ||
                                      _checking ||
                                      _databaseHealthy != true ||
                                      _pendingCount == null ||
                                      _pendingCount == 0
                                  ? null
                                  : _syncPending,
                              icon: _syncing
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.sync, size: 18),
                              label: Text(
                                _databaseHealthy != true
                                    ? 'File locale à vérifier'
                                    : _pendingCount == null
                                    ? 'File locale indisponible'
                                    : _pendingCount == 0
                                    ? 'Aucune vente en attente'
                                    : 'Tenter la synchronisation ($_pendingCount)',
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: _copyDiagnostic,
                              icon: const Icon(
                                Icons.content_copy_outlined,
                                size: 18,
                              ),
                              label: const Text('Copier le diagnostic'),
                            ),
                          ],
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
                          title: 'Guide de reprise',
                          subtitle: 'Étapes sûres en cas d’incident',
                        ),
                        const SizedBox(height: 12),
                        _GuideStep(
                          number: '1',
                          title: 'Si le backend est indisponible',
                          detail: 'Les ventes continuent d’être enregistrées localement. Vérifiez le réseau puis relancez le diagnostic.',
                        ),
                        const Divider(),
                        _GuideStep(
                          number: '2',
                          title: 'Si des ventes sont en attente',
                          detail: 'Envoyez les ventes prêtes. Les tentatives différées suivront leur fenêtre de reprise.',
                        ),
                        const Divider(),
                        _GuideStep(
                          number: '3',
                          title: 'Si une vente est en échec',
                          detail: 'Consultez la section Synchronisation pour examiner chaque vente avant une nouvelle tentative ou annulation.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Le diagnostic copié ne contient ni jeton de session ni détail des ventes.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({
    required this.title,
    required this.icon,
    required this.healthy,
    required this.message,
    required this.detail,
  });

  final String title;
  final IconData icon;
  final bool? healthy;
  final String message;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = healthy == null
        ? MetricTone.neutral
        : healthy!
        ? MetricTone.success
        : MetricTone.danger;
    final status = healthy == null
        ? 'À vérifier'
        : healthy!
        ? 'Opérationnel'
        : 'Attention requise';

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: DesignTokens.accentPrimary),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
              StatusPill(label: status, tone: tone),
            ],
          ),
          const SizedBox(height: 12),
          Text(message, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 5),
          Text(detail, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _GuideStep extends StatelessWidget {
  const _GuideStep({
    required this.number,
    required this.title,
    required this.detail,
  });

  final String number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: DesignTokens.bgSurfaceMuted,
          foregroundColor: DesignTokens.accentPrimary,
          child: Text(number, style: theme.textTheme.labelMedium),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 3),
              Text(detail, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
