import 'package:flutter/material.dart';

/// Manager shell. Catalogue, stock and reports arrive in later tasks.
class ManagerHomePage extends StatelessWidget {
  const ManagerHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Espace manager')),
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
