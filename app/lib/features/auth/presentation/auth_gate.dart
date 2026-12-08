import 'package:flutter/material.dart';

import '../../cashier/presentation/cashier_home_page.dart';
import '../../catalogue/data/catalogue_remote.dart';
import '../../manager/presentation/manager_home_page.dart';
import '../application/session_controller.dart';
import 'login_page.dart';
import 'session_expired_page.dart';

/// Chooses the visible screen from the session state and role.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.session, this.catalogue});

  final SessionController session;
  final CatalogueRemote? catalogue;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: session,
      builder: (context, _) {
        if (!session.initialized) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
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
            catalogue: catalogue,
          );
        }
        if (user.isManager) {
          return ManagerHomePage(
            user: user,
            onLogout: session.logout,
          );
        }
        return const Scaffold(
          body: Center(child: Text('Rôle utilisateur non reconnu.')),
        );
      },
    );
  }
}
