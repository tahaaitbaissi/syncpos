import 'package:flutter/material.dart';

import '../../../components/ui/primitives.dart';
import '../../../core/theme/app_theme.dart';
import '../application/session_controller.dart';

/// Shown when the offline session window has elapsed.
class SessionExpiredPage extends StatelessWidget {
  const SessionExpiredPage({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Panel(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandMark(size: 32),
                  const SizedBox(height: 22),
                  Text('Session expirée', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(
                    'Votre session hors-ligne a atteint sa limite de 12 heures. Reconnectez-vous pour continuer à vendre.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: DesignTokens.textSecondary),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: DesignTokens.bgCanvas,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: DesignTokens.borderSubtle),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.inventory_2_outlined,
                            size: 18, color: DesignTokens.textSecondary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Les ventes en attente sont conservées sur cet appareil.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: session.busy ? null : session.logout,
                    child: session.busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Se reconnecter'),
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
