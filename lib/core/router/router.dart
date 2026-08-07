import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers.dart';
import '../widgets/shell_screen.dart';
import '../../features/landing/presentation/landing_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/complete_signup_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/events/presentation/events_screen.dart';
import '../../features/events/presentation/event_detail_screen.dart';
import '../../features/events/presentation/create_event_screen.dart';
import '../../features/events/presentation/import_splitwise_screen.dart';
import '../../features/events/presentation/join_event_screen.dart';
import '../../features/expenses/presentation/create_expense_screen.dart';
import '../../features/expenses/presentation/expense_detail_screen.dart';
import '../../features/expenses/presentation/share_bill_screen.dart';
import '../../features/friends/presentation/friends_screen.dart';
import '../../features/friends/presentation/friend_detail_screen.dart';
import '../../features/friends/presentation/add_friend_screen.dart';
import '../../features/personal_expenses/presentation/personal_expenses_screen.dart';
import '../../features/account/presentation/account_screen.dart';
import '../../features/legal/presentation/legal_screen.dart';
import '../../features/settlements/presentation/payment_screen.dart';
import '../../features/admin/presentation/admin_dashboard_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final isAuthenticated = ref.watch(isAuthenticatedProvider);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/landing',
    // Unknown locations (stale links, auth deep-link callbacks such as
    // com.splitllm.app://login-callback) land safely instead of erroring;
    // the redirect below then sends signed-in users to /home.
    onException: (context, state, router) => router.go('/landing'),
    redirect: (context, state) {
      final isLoggingIn = state.matchedLocation == '/login';
      final isLanding = state.matchedLocation == '/landing';
      final isPayment = state.matchedLocation.startsWith('/payments');
      final isLegal = state.matchedLocation == '/privacy' ||
          state.matchedLocation == '/terms';
      // Group links have to open for people who have no account yet — the
      // screen itself asks them to sign in and remembers where they were going.
      final isJoin = state.matchedLocation.startsWith('/join/');
      // Signed in but no account yet: this is the only place to fix that.
      final isCompletingSignup = state.matchedLocation == '/complete-signup';

      // Allow payment, legal and join pages without auth
      if (isPayment || isLegal || isJoin) return null;
      if (isCompletingSignup) return isAuthenticated ? null : '/landing';

      if (!isAuthenticated && !isLoggingIn && !isLanding) {
        return '/landing';
      }

      if (isAuthenticated && (isLoggingIn || isLanding)) {
        return '/home';
      }

      return null;
    },
    routes: [
      // Landing route
      GoRoute(
        path: '/landing',
        builder: (context, state) => const LandingScreen(),
      ),

      // Login route (no shell)
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),

      // Group join link (no shell; works signed out)
      GoRoute(
        path: '/join/:code',
        builder: (context, state) => JoinEventScreen(
          code: state.pathParameters['code'] ?? '',
        ),
      ),

      // Invite-code prompt for a session with no account behind it yet
      GoRoute(
        path: '/complete-signup',
        builder: (context, state) => const CompleteSignupScreen(),
      ),

      // Public payment route (no shell)
      GoRoute(
        path: '/payments/:id',
        builder: (context, state) => PaymentScreen(
          paymentId: state.pathParameters['id'] ?? '',
        ),
      ),

      // Public legal pages (no shell; also the store-required hosted URLs)
      GoRoute(
        path: '/privacy',
        builder: (context, state) => const LegalScreen.privacy(),
      ),
      GoRoute(
        path: '/terms',
        builder: (context, state) => const LegalScreen.terms(),
      ),

      // Authenticated routes with shell (nav bars)
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => ShellScreen(child: child),
        routes: [
          GoRoute(
            path: '/home',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: DashboardScreen(),
            ),
          ),
          GoRoute(
            path: '/events',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: EventsScreen(),
            ),
          ),
          GoRoute(
            path: '/event/:eventId',
            builder: (context, state) => EventDetailScreen(
              eventId: state.pathParameters['eventId'] ?? '',
            ),
          ),
          GoRoute(
            path: '/event/:eventId/edit',
            builder: (context, state) => CreateEventScreen(
              eventId: state.pathParameters['eventId'],
            ),
          ),
          GoRoute(
            path: '/create-event',
            builder: (context, state) => const CreateEventScreen(),
          ),
          GoRoute(
            path: '/import-splitwise',
            builder: (context, state) => const ImportSplitwiseScreen(),
          ),
          // Same importer, pointed at a group that already exists: only the
          // expenses that are not in it yet get added.
          GoRoute(
            path: '/event/:eventId/import',
            builder: (context, state) => ImportSplitwiseScreen(
              eventId: state.pathParameters['eventId'],
            ),
          ),
          GoRoute(
            path: '/friends',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: FriendsScreen(),
            ),
          ),
          GoRoute(
            path: '/friend/:friendId',
            builder: (context, state) => FriendDetailScreen(
              friendId: state.pathParameters['friendId'] ?? '',
            ),
          ),
          GoRoute(
            path: '/add-friend/:friendId',
            builder: (context, state) => AddFriendScreen(
              friendCode: state.pathParameters['friendId'] ?? '',
            ),
          ),
          GoRoute(
            path: '/personal-expenses',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: PersonalExpensesScreen(),
            ),
          ),
          GoRoute(
            path: '/user-account',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: AccountScreen(),
            ),
          ),
          GoRoute(
            path: '/createExpense',
            builder: (context, state) => const CreateExpenseScreen(),
          ),
          // Group/friend expenses use the split UI (equal/percentage/custom),
          // which builds the shares + payShares the backend needs. Personal
          // expenses use CreateExpenseScreen via /createExpense above.
          GoRoute(
            path: '/createExpense/:type/:id',
            builder: (context, state) => ShareBillScreen(
              contextType: state.pathParameters['type'],
              contextId: state.pathParameters['id'],
            ),
          ),
          GoRoute(
            path: '/expense/:expenseId',
            builder: (context, state) => ExpenseDetailScreen(
              expenseId: state.pathParameters['expenseId'] ?? '',
            ),
          ),
          GoRoute(
            path: '/expense/:expenseId/edit',
            builder: (context, state) => CreateExpenseScreen(
              expenseId: state.pathParameters['expenseId'],
            ),
          ),
          GoRoute(
            path: '/admin',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: AdminDashboardScreen(),
            ),
          ),
        ],
      ),
    ],
  );
});
