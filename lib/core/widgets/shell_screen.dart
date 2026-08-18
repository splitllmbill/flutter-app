import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../utils/app_theme.dart';
import '../utils/error_messages.dart';
import '../providers.dart';
import '../services/update_service.dart';

/// Runs the update check once per app session, the first time the shell mounts.
bool _updateChecked = false;

/// App shell with responsive navigation (side nav on desktop, bottom nav on mobile).
class ShellScreen extends ConsumerStatefulWidget {
  final Widget child;

  const ShellScreen({super.key, required this.child});

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  @override
  void initState() {
    super.initState();
    if (!_updateChecked) {
      _updateChecked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) maybePromptForUpdate(context, ref);
      });
    }
  }

  int _getDesktopSelectedIndex(BuildContext context, bool isAdmin) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location.startsWith('/home')) return 0;
    if (location.startsWith('/event') || location.startsWith('/create-event')) {
      return 1;
    }
    if (location.startsWith('/friend') || location.startsWith('/add-friend')) {
      return 2;
    }
    if (location.startsWith('/personal-expenses') ||
        location.startsWith('/expense') ||
        location.startsWith('/createExpense')) {
      return 3;
    }
    if (location.startsWith('/activity')) return 4;
    if (location.startsWith('/user-account') || location.startsWith('/cards')) {
      return 5;
    }
    // The Admin destination only exists once the account has loaded and
    // reports role=admin; selecting index 6 before then would be out of range.
    if (location.startsWith('/admin')) return isAdmin ? 6 : 0;
    return 0;
  }

  /// Mobile navigation intentionally stays at five destinations. Account,
  /// activity, cards, and the admin console are all reached through More.
  int _getMobileSelectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location.startsWith('/home')) return 0;
    if (location.startsWith('/event') || location.startsWith('/create-event')) {
      return 1;
    }
    if (location.startsWith('/friend') || location.startsWith('/add-friend')) {
      return 2;
    }
    if (location.startsWith('/personal-expenses') ||
        location.startsWith('/expense') ||
        location.startsWith('/createExpense')) {
      return 3;
    }
    return 4;
  }

  void _onItemTapped(BuildContext context, int index) {
    switch (index) {
      case 0:
        context.go('/home');
      case 1:
        context.go('/events');
      case 2:
        context.go('/friends');
      case 3:
        context.go('/personal-expenses');
      case 4:
        context.go('/activity');
      case 5:
        context.go('/user-account');
      case 6:
        context.go('/admin');
    }
  }

  void _onMobileItemTapped(BuildContext context, int index) {
    switch (index) {
      case 0:
        context.go('/home');
      case 1:
        context.go('/events');
      case 2:
        context.go('/friends');
      case 3:
        context.go('/personal-expenses');
      case 4:
        context.go('/user-account');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWideScreen = MediaQuery.of(context).size.width >= 800;
    final accountAsync = ref.watch(userAccountProvider);
    final isAdmin = accountAsync.value?['role'] == 'admin';
    final desktopSelectedIndex = _getDesktopSelectedIndex(context, isAdmin);

    // Hold the authenticated screens back until the backend user exists,
    // otherwise their initState requests race registration and 400.
    final registration = ref.watch(backendRegistrationProvider);
    final content = registration.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _RegistrationError(error: error),
      data: (_) => widget.child,
    );

    if (isWideScreen) {
      return Scaffold(
        body: Row(
          children: [
            // Keep the rail surface behind the status bar but its content
            // below it (tablets run edge-to-edge like phones).
            Container(
              color: AppTheme.surfaceColor,
              child: SafeArea(
                right: false,
                child: _SideNavBar(
                  selectedIndex: desktopSelectedIndex,
                  isAdmin: isAdmin,
                  onItemTapped: (index) => _onItemTapped(context, index),
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      body: content,
      bottomNavigationBar: _BottomNavBar(
        selectedIndex: _getMobileSelectedIndex(context),
        onItemTapped: (index) => _onMobileItemTapped(context, index),
      ),
    );
  }
}

/// Shown when the signed-in user could not be registered with the backend.
///
/// The common cause is a signup that never carried a valid invite code, which
/// leaves an authenticated session that no API call will accept — so the only
/// way out is signing back in with one.
class _RegistrationError extends ConsumerWidget {
  final Object error;

  const _RegistrationError({required this.error});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final message = friendlyError(
      error,
      fallback: "We couldn't finish setting up your account.",
    );

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.person_off_outlined,
                size: 64, color: AppTheme.textSecondary),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: () => ref.invalidate(backendRegistrationProvider),
                  child: const Text('Retry'),
                ),
                ElevatedButton(
                  onPressed: () => ref.read(authServiceProvider).signOut(),
                  child: const Text('Back to sign in'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SideNavBar extends StatelessWidget {
  final int selectedIndex;
  final bool isAdmin;
  final ValueChanged<int> onItemTapped;

  const _SideNavBar({
    required this.selectedIndex,
    required this.isAdmin,
    required this.onItemTapped,
  });

  @override
  Widget build(BuildContext context) {
    return NavigationRail(
      selectedIndex: selectedIndex,
      onDestinationSelected: onItemTapped,
      backgroundColor: AppTheme.surfaceColor,
      indicatorColor: AppTheme.primaryColor.withValues(alpha: 0.2),
      leading: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.receipt_long_rounded,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'SplitLLM',
              style: TextStyle(
                color: AppTheme.primaryColor,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
      extended: MediaQuery.of(context).size.width >= 1200,
      destinations: [
        const NavigationRailDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard_rounded),
          label: Text('Home'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.event_outlined),
          selectedIcon: Icon(Icons.event_rounded),
          label: Text('Events'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.people_outline),
          selectedIcon: Icon(Icons.people_rounded),
          label: Text('Friends'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.account_balance_wallet_outlined),
          selectedIcon: Icon(Icons.account_balance_wallet_rounded),
          label: Text('Expenses'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.history_outlined),
          selectedIcon: Icon(Icons.history),
          label: Text('Activity'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person_rounded),
          label: Text('Account'),
        ),
        if (isAdmin)
          const NavigationRailDestination(
            icon: Icon(Icons.admin_panel_settings_outlined),
            selectedIcon: Icon(Icons.admin_panel_settings),
            label: Text('Admin'),
          ),
      ],
    );
  }
}

class _BottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemTapped;

  const _BottomNavBar({
    required this.selectedIndex,
    required this.onItemTapped,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: onItemTapped,
        backgroundColor: Colors.transparent,
        indicatorColor: AppTheme.primaryColor.withValues(alpha: 0.2),
        height: 65,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.event_outlined),
            selectedIcon: Icon(Icons.event_rounded),
            label: 'Events',
          ),
          const NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'Friends',
          ),
          const NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Expenses',
          ),
          const NavigationDestination(
            icon: Icon(Icons.more_horiz),
            selectedIcon: Icon(Icons.more),
            label: 'More',
          ),
        ],
      ),
    );
  }
}
