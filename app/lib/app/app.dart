import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/config/app_config.dart';
import '../core/network/server_reachability.dart';
import '../core/storage/session_store.dart';
import '../core/theme/app_theme.dart';
import '../data/local/app_database.dart';
import '../features/auth/application/session_controller.dart';
import '../features/auth/data/auth_api.dart';
import '../features/auth/presentation/auth_gate.dart';
import '../features/catalogue/data/catalogue_remote.dart';
import '../features/catalogue/data/catalogue_repository.dart';
import '../features/manager/data/manager_repository.dart';
import '../features/manager/data/report_repository.dart';
import '../features/sync/application/batch_sync_service.dart';
import '../features/sync/data/sync_api.dart';

/// Root application widget.
class SyncPosApp extends StatefulWidget {
  const SyncPosApp({super.key, this.sessionController});

  /// Injection point for tests; production builds create the real controller.
  final SessionController? sessionController;

  @override
  State<SyncPosApp> createState() => _SyncPosAppState();
}

class _SyncPosAppState extends State<SyncPosApp> {
  late final SessionController _session;
  ApiClient? _client;
  ServerReachability? _reachability;
  CatalogueRemote? _catalogue;
  AppDatabase? _database;
  CatalogueRepository? _catalogueRepository;
  LocalSaleDao? _saleDao;
  BatchSyncService? _syncService;
  ManagerRepository? _managerRepository;
  ReportRepository? _reportRepository;

  @override
  void initState() {
    super.initState();
    if (widget.sessionController != null) {
      _session = widget.sessionController!;
    } else {
      final store = SecureSessionStore();
      _client = ApiClient(
        baseUrl: Uri.parse(AppConfig.apiBaseUrl),
        sessionStore: store,
      );
      _reachability = ServerReachability(
        baseUrl: Uri.parse(AppConfig.apiBaseUrl),
      );
      _session = SessionController(
        store: store,
        authApi: HttpAuthApi(_client!),
      );
      _catalogue = HttpCatalogueRemote(_client!);
      _database = AppDatabase.open();
      _saleDao = LocalSaleDao(_database!);
      _catalogueRepository = CatalogueRepository(
        local: _database!.localCatalogueDao,
        remote: _catalogue!,
      );
      _syncService = BatchSyncService(
        local: _saleDao!,
        api: HttpSyncApi(_client!),
      );
      _managerRepository = HttpManagerRepository(_client!);
      _reportRepository = HttpReportRepository(_client!);
    }
    _session.restore();
  }

  @override
  void dispose() {
    _client?.close();
    _reachability?.close();
    if (_database != null) {
      unawaited(_database!.close());
    }
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SyncPOS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: AuthGate(
        session: _session,
        reachability: _reachability,
        catalogue: _catalogue,
        catalogueRepository: _catalogueRepository,
        saleDao: _saleDao,
        syncService: _syncService,
        managerRepository: _managerRepository,
        reportRepository: _reportRepository,
      ),
    );
  }
}
