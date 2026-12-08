import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../ui/primitives.dart';

/// Honest placeholder for a shell section that is not implemented yet.
class ComingSoonPage extends StatelessWidget {
  const ComingSoonPage({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String eyebrow;
  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: title,
          description: description,
          actions: const [
            StatusPill(label: 'Bientôt disponible', tone: MetricTone.warning),
          ],
        ),
        const SizedBox(height: DesignTokens.gridGap),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(eyebrow.toUpperCase(), style: theme.textTheme.labelSmall),
              const SizedBox(height: 18),
              EmptyState(
                icon: icon,
                title: 'Cette section est en préparation',
                message:
                    'Elle sera activée dans une prochaine version. Les fondations nécessaires sont déjà en place.',
              ),
              const Divider(),
              const SizedBox(height: 14),
              Text(
                'En attendant, utilisez le tableau de bord pour accéder aux actions disponibles.',
                style: theme.textTheme.bodySmall?.copyWith(color: DesignTokens.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
