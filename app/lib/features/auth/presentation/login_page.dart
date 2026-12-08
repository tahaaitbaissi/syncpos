import 'package:flutter/material.dart';

import '../../../components/ui/primitives.dart';
import '../../../core/theme/app_theme.dart';
import '../application/session_controller.dart';

/// Login screen backed by the real `/api/v1/auth/login` call.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.session});

  final SessionController session;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    await widget.session.login(_username.text.trim(), _password.text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          if (wide) {
            return Row(
              children: [
                const Expanded(flex: 5, child: _BrandPanel()),
                Expanded(
                  flex: 6,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: _LoginForm(
                          formKey: _formKey,
                          username: _username,
                          password: _password,
                          session: widget.session,
                          onSubmit: _submit,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _CompactBrand(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 40),
                  child: _LoginForm(
                    formKey: _formKey,
                    username: _username,
                    password: _password,
                    session: widget.session,
                    onSubmit: _submit,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _LoginForm extends StatelessWidget {
  const _LoginForm({
    required this.formKey,
    required this.username,
    required this.password,
    required this.session,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController username;
  final TextEditingController password;
  final SessionController session;
  final Future<void> Function() onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Form(
      key: formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('CONNEXION', style: theme.textTheme.labelSmall),
            const SizedBox(height: 10),
            Text('Accéder à la caisse', style: theme.textTheme.displaySmall),
            const SizedBox(height: 8),
            Text(
              'Identifiez-vous pour ouvrir votre session de travail.',
              style: theme.textTheme.bodyMedium?.copyWith(color: DesignTokens.textSecondary),
            ),
            const SizedBox(height: 28),
            TextFormField(
              controller: username,
              enabled: !session.busy,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              decoration: const InputDecoration(
                labelText: 'Identifiant',
                hintText: 'ex. cashier',
                prefixIcon: Icon(Icons.person_outline, size: 20),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Identifiant requis'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: password,
              enabled: !session.busy,
              obscureText: true,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => onSubmit(),
              decoration: const InputDecoration(
                labelText: 'Mot de passe',
                prefixIcon: Icon(Icons.lock_outline, size: 20),
              ),
              validator: (value) =>
                  value == null || value.isEmpty ? 'Mot de passe requis' : null,
            ),
            if (session.error != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: DesignTokens.statusDanger.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: DesignTokens.statusDanger.withValues(alpha: 0.25)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline, size: 18, color: DesignTokens.statusDanger),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        session.error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: DesignTokens.statusDanger,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: session.busy ? null : onSubmit,
              child: session.busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Se connecter'),
            ),
            const SizedBox(height: 18),
            Text(
              'Version locale 0.1.0 · Les ventes restent disponibles hors ligne.',
              style: theme.textTheme.bodySmall?.copyWith(color: DesignTokens.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: DesignTokens.accentPrimary,
      padding: const EdgeInsets.all(48),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                BrandMark(onDark: true),
                SizedBox(width: 12),
                Text(
                  'SyncPOS',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              'La caisse continue,\nquand le réseau s’arrête.',
              style: theme.textTheme.displaySmall?.copyWith(
                color: Colors.white,
                fontSize: 38,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 18),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Text(
                'Encaissez hors ligne, synchronisez au retour du réseau et gardez un stock central fiable.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: Colors.white.withValues(alpha: 0.78),
                ),
              ),
            ),
            const SizedBox(height: 40),
            const _BrandPoint(
              index: '01',
              title: 'Vente hors ligne',
              description: 'Enregistrement local immédiat, sans dépendance réseau.',
            ),
            const _BrandPoint(
              index: '02',
              title: 'Synchronisation idempotente',
              description: 'Chaque vente porte un UUID unique ; aucun doublon.',
            ),
            const _BrandPoint(
              index: '03',
              title: 'Stock réconcilié',
              description: 'Le stock central ne passe jamais sous zéro.',
            ),
            const Spacer(),
            Text(
              'Point de vente hors-ligne',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandPoint extends StatelessWidget {
  const _BrandPoint({
    required this.index,
    required this.title,
    required this.description,
  });

  final String index;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 30,
            child: Text(
              index,
              style: theme.textTheme.labelSmall?.copyWith(
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.62),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactBrand extends StatelessWidget {
  const _CompactBrand();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: DesignTokens.accentPrimary,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                BrandMark(onDark: true, size: 30),
                SizedBox(width: 10),
                Text(
                  'SyncPOS',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'La caisse continue,\nquand le réseau s’arrête.',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                height: 1.2,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Point de vente hors-ligne',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.62),
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
