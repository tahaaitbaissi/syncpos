import 'package:flutter/material.dart';

import '../features/auth/presentation/login_page.dart';
import '../features/cashier/presentation/cashier_home_page.dart';
import '../features/manager/presentation/manager_home_page.dart';

/// Root application widget.
///
/// Authentication/session wiring arrives in TASK-018; this shell establishes routes and the
/// visual baseline.
class SyncPosApp extends StatelessWidget {
  const SyncPosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SyncPOS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E40AF)),
        useMaterial3: true,
      ),
      initialRoute: '/login',
      routes: {
        '/login': (context) => const LoginPage(),
        '/cashier': (context) => const CashierHomePage(),
        '/manager': (context) => const ManagerHomePage(),
      },
    );
  }
}
