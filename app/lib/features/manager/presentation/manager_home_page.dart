import 'package:flutter/material.dart';

import '../../auth/domain/session_user.dart';

/// Manager shell. Catalogue, stock and reports arrive in later tasks.
class ManagerHomePage extends StatelessWidget {
  const ManagerHomePage({
    super.key,
    required this.user,
    required this.onLogout,
  });

  final SessionUser user;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Espace manager'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Center(child: Text(user.fullName)),
          ),
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: onLogout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          _ModuleCard(
            icon: Icons.category_outlined,
            title: 'Catalogue',
            subtitle: 'La gestion locale du catalogue arrive à l’étape TASK-019.',
          ),
          _ModuleCard(
            icon: Icons.inventory_outlined,
            title: 'Stock',
            subtitle: 'Les ajustements sont disponibles côté backend (TASK-009).',
          ),
          _ModuleCard(
            icon: Icons.bar_chart,
            title: 'Rapports',
            subtitle: 'Les rapports backend sont disponibles (TASK-015).',
          ),
        ],
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
      ),
    );
  }
}
