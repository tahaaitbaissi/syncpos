import 'package:flutter/material.dart';

/// Cashier shell. The sale flow arrives in later tasks.
class CashierHomePage extends StatelessWidget {
  const CashierHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Espace caissier')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          _ModuleCard(
            icon: Icons.shopping_cart_outlined,
            title: 'Nouvelle vente',
            subtitle: 'Le panier et l’encaissement arrivent à l’étape TASK-020.',
          ),
          _ModuleCard(
            icon: Icons.sync,
            title: 'Synchronisation',
            subtitle: 'La file hors-ligne arrive à l’étape TASK-022.',
          ),
          _ModuleCard(
            icon: Icons.inventory_2_outlined,
            title: 'Stock local',
            subtitle: 'La base locale arrive à l’étape TASK-017.',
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
