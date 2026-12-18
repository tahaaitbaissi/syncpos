import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../features/auth/domain/session_user.dart';
import '../ui/primitives.dart';

/// One shell destination.
class ShellDestination {
  const ShellDestination({
    required this.label,
    required this.icon,
    required this.builder,
  });

  final String label;
  final IconData icon;
  final WidgetBuilder builder;
}

/// Responsive application shell: restrained sidebar on wide screens, bottom navigation on narrow.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.user,
    required this.onLogout,
    required this.destinations,
    this.selectedIndex,
    this.syncState = SyncBadgeState.offline,
    this.pendingSyncCount = 0,
    this.onSyncTap,
  });

  final SessionUser user;
  final Future<void> Function() onLogout;
  final List<ShellDestination> destinations;
  final ValueNotifier<int>? selectedIndex;
  final SyncBadgeState syncState;
  final int pendingSyncCount;
  final VoidCallback? onSyncTap;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _selected = widget.selectedIndex?.value ?? 0;

  @override
  void initState() {
    super.initState();
    widget.selectedIndex?.addListener(_onExternalSelection);
  }

  @override
  void dispose() {
    widget.selectedIndex?.removeListener(_onExternalSelection);
    super.dispose();
  }

  void _onExternalSelection() {
    if (!mounted) {
      return;
    }
    final value = widget.selectedIndex?.value ?? 0;
    if (value != _selected) {
      setState(() => _selected = value);
    }
  }

  void _select(int index) {
    setState(() => _selected = index);
    widget.selectedIndex?.value = index;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 960;
        final destination = widget.destinations[_selected];
        if (wide) {
          return Scaffold(
            body: Row(
              children: [
                _Sidebar(
                  user: widget.user,
                  selected: _selected,
                  destinations: widget.destinations,
                  onSelected: _select,
                  onLogout: widget.onLogout,
                ),
                Expanded(
                  child: Column(
                    children: [
                      _TopBar(
                        title: destination.label,
                        user: widget.user,
                        onLogout: widget.onLogout,
                        syncState: widget.syncState,
                        pendingSyncCount: widget.pendingSyncCount,
                        onSyncTap: widget.onSyncTap,
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1120),
                              child: destination.builder(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const BrandMark(size: 26),
                const SizedBox(width: 10),
                Text(destination.label),
              ],
            ),
            actions: [
              SyncStatusPill(
                state: widget.syncState,
                pendingCount: widget.pendingSyncCount,
                compact: true,
                onTap: widget.onSyncTap,
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Se déconnecter',
                onPressed: widget.onLogout,
                icon: const Icon(Icons.logout, size: 20),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              DesignTokens.screenPadding,
              DesignTokens.screenPadding,
              DesignTokens.screenPadding,
              24,
            ),
            child: destination.builder(context),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selected,
            onDestinationSelected: _select,
            destinations: widget.destinations
                .map(
                  (destination) => NavigationDestination(
                    icon: Icon(destination.icon, size: 21),
                    label: destination.label,
                  ),
                )
                .toList(),
          ),
        );
      },
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.user,
    required this.selected,
    required this.destinations,
    required this.onSelected,
    required this.onLogout,
  });

  final SessionUser user;
  final int selected;
  final List<ShellDestination> destinations;
  final ValueChanged<int> onSelected;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 220,
      decoration: const BoxDecoration(
        color: DesignTokens.bgSurface,
        border: Border(right: BorderSide(color: DesignTokens.borderSubtle)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 26),
              child: Row(
                children: [
                  const BrandMark(size: 30),
                  const SizedBox(width: 10),
                  Text(
                    'SyncPOS',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 17,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  for (var index = 0; index < destinations.length; index++)
                    _NavItem(
                      destination: destinations[index],
                      selected: index == selected,
                      onTap: () => onSelected(index),
                    ),
                ],
              ),
            ),
            const Spacer(),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Divider(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 18),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.fullName,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user.isManager ? 'Manager' : 'Caissier',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Se déconnecter',
                    onPressed: onLogout,
                    icon: const Icon(Icons.logout, size: 19),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Text(
                'Version locale 0.1.0',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: DesignTokens.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final ShellDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected ? DesignTokens.accentPrimary : DesignTokens.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? DesignTokens.bgSurfaceMuted : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: DesignTokens.touchTarget),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(destination.icon, size: 20, color: color),
                const SizedBox(width: 10),
                Text(
                  destination.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.user,
    required this.onLogout,
    required this.syncState,
    required this.pendingSyncCount,
    this.onSyncTap,
  });

  final String title;
  final SessionUser user;
  final Future<void> Function() onLogout;
  final SyncBadgeState syncState;
  final int pendingSyncCount;
  final VoidCallback? onSyncTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: DesignTokens.screenPadding),
      decoration: const BoxDecoration(
        color: DesignTokens.bgSurface,
        border: Border(bottom: BorderSide(color: DesignTokens.borderSubtle)),
      ),
      child: Row(
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const Spacer(),
          SyncStatusPill(
            state: syncState,
            pendingCount: pendingSyncCount,
            onTap: onSyncTap,
          ),
          const SizedBox(width: 16),
          Text(
            user.fullName,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: DesignTokens.textPrimary,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '· ${user.isManager ? 'Manager' : 'Caissier'}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: onLogout,
            icon: const Icon(Icons.logout, size: 19),
          ),
        ],
      ),
    );
  }
}
