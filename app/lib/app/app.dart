import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/config/app_config.dart';
import '../core/storage/session_store.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/application/session_controller.dart';
import '../features/auth/data/auth_api.dart';
import '../features/auth/presentation/auth_gate.dart';
import '../features/catalogue/data/catalogue_remote.dart';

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
  CatalogueRemote? _catalogue;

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
      _session = SessionController(
        store: store,
        authApi: HttpAuthApi(_client!),
      );
      _catalogue = HttpCatalogueRemote(_client!);
    }
    _session.restore();
  }

  @override
  void dispose() {
    _client?.close();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SyncPOS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: AuthGate(session: _session, catalogue: _catalogue),
    );
  }
}
