import 'package:flutter/material.dart';

import '../application/session_controller.dart';

/// Shown when the offline session window has elapsed.
class SessionExpiredPage extends StatelessWidget {
  const SessionExpiredPage({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.timer_off_outlined, size: 56),
                const SizedBox(height: 16),
                const Text(
                  'Session hors-ligne expirée',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Reconnectez-vous pour continuer à vendre. Les ventes en attente sont conservées.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: session.busy ? null : session.logout,
                  icon: const Icon(Icons.login),
                  label: const Text('Se reconnecter'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
