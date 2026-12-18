import 'package:flutter/material.dart';

import '../../../core/network/server_reachability.dart';
import '../../../data/local/app_database.dart';
import '../../cashier/presentation/cashier_home_page.dart';
import '../../catalogue/data/catalogue_remote.dart';
import '../../catalogue/data/catalogue_repository.dart';
import '../../manager/data/manager_repository.dart';
import '../../manager/data/report_repository.dart';
import '../../manager/presentation/manager_home_page.dart';
import '../../sync/application/batch_sync_service.dart';
import '../application/session_controller.dart';
import 'login_page.dart';
import 'session_expired_page.dart';

/// Chooses the visible screen from the session state and role.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.session,
    this.reachability,
    this.catalogue,
    this.catalogueRepository,
    this.saleDao,
    this.syncService,
    this.managerRepository,
    this.reportRepository,
  });

  final SessionController session;
  final ServerReachability? reachability;
  final CatalogueRemote? catalogue;
  final CatalogueRepository? catalogueRepository;
  final LocalSaleDao? saleDao;
  final BatchSyncService? syncService;
  final ManagerRepository? managerRepository;
  final ReportRepository? reportRepository;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: session,
      builder: (context, _) {
        if (!session.initialized) {
          return const _StartupSplash();
        }
        final user = session.user;
        if (user == null) {
          return LoginPage(session: session);
        }
        if (!session.isSessionValid) {
          return SessionExpiredPage(session: session);
        }
        if (user.isCashier) {
          return CashierHomePage(
            user: user,
            onLogout: session.logout,
            reachability: reachability,
            catalogue: catalogue,
            catalogueRepository: catalogueRepository,
            saleDao: saleDao,
            syncService: syncService,
          );
        }
        if (user.isManager) {
          return ManagerHomePage(
            user: user,
            onLogout: session.logout,
            reachability: reachability,
            managerRepository: managerRepository,
            reportRepository: reportRepository,
            saleDao: saleDao,
            syncService: syncService,
          );
        }
        return const Scaffold(
          body: Center(child: Text('Rôle utilisateur non reconnu.')),
        );
      },
    );
  }
}

class _StartupSplash extends StatelessWidget {
  const _StartupSplash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FF),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/images/syncpos_logo.png',
              width: 280,
              fit: BoxFit.contain,
              semanticLabel: 'SyncPOS',
            ),
            const SizedBox(height: 28),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Sell. Sync. Grow.',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: const Color(0xFF64748B),
                letterSpacing: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
