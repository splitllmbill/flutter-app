import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers.dart';
import '../widgets/shell_screen.dart';
import '../../features/landing/presentation/landing_screen.dart';
import '../../features/auth/presentation/complete_signup_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/device_approval_screen.dart';
import '../../features/auth/presentation/device_login_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/events/presentation/events_screen.dart';
import '../../features/events/presentation/event_detail_screen.dart';
import '../../features/events/presentation/create_event_screen.dart';
import '../../features/events/presentation/import_splitwise_screen.dart';
import '../../features/events/presentation/join_group_screen.dart';
import '../../features/expenses/presentation/bulk_import_screen.dart';
import '../../features/expenses/presentation/create_expense_screen.dart';
import '../../features/expenses/presentation/expense_detail_screen.dart';
import '../../features/expenses/presentation/share_bill_screen.dart';
import '../../features/expenses/presentation/statement_import_screen.dart';
import '../../features/friends/presentation/friends_screen.dart';
import '../../features/friends/presentation/friend_detail_screen.dart';
import '../../features/friends/presentation/add_friend_screen.dart';
import '../../features/personal_expenses/presentation/personal_expenses_screen.dart';
import '../../features/recurring/presentation/create_recurring_screen.dart';
import '../../features/recurring/presentation/recurring_screen.dart';
import '../../features/account/presentation/account_screen.dart';
import '../../features/legal/presentation/legal_screen.dart';
import '../../features/settlements/presentation/payment_screen.dart';
import '../../features/admin/presentation/admin_dashboard_screen.dart';
import '../../features/activity/presentation/activity_screen.dart';
import '../../features/cards/presentation/cards_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final isAuthenticated = ref.watch(isAuthenticatedProvider);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    // Unknown locations (stale links, auth deep-link callbacks such as
    // com.splitllm.app://login-callback) land safely instead of erroring;
    // the redirect below then sends signed-in users to /home.
    onException: (context, state, router) => router.go('/'),
    redirect: (context, state) {
      final isLoggingIn = state.matchedLocation == '/login';
      final isLanding = state.matchedLocation == '/';
      final isPayment = state.matchedLocation.startsWith('/payments');
      final isLegal = state.matchedLocation == '/privacy' ||
          state.matchedLocation == '/terms';
      // Invite links have to survive being opened by someone with no account:
      // bouncing them to the landing page would drop the code they arrived with.
      final isInvite = state.matchedLocation.startsWith('/join/') ||
          state.matchedLocation.startsWith('/i/');
      // Signed in but the account is gated: this is the only place to fix it.
      final isCompletingSignup = state.matchedLocation == '/complete-signup';
      final isDeviceAuth = state.matchedLocation == '/device-login' ||
          state.matchedLocation == '/device' ||
          state.matchedLocation.startsWith('/device-login/');

      // Allow payment, legal and invite pages without auth
      if (isPayment || isLegal || isInvite || isDeviceAuth) return null;
      if (isCompletingSignup) return isAuthenticated ? null : '/';

      if (!isAuthenticated && !isLoggingIn && !isLanding) {
        return '/';
      }

      if (isAuthenticated && (isLoggingIn || isLanding)) {
        return '/home';
      }

      return null;
    },
    routes: [
      // Landing route — the public home page for signed-out visitors.
      GoRoute(
        path: '/',
        builder: (context, state) => const LandingScreen(),
      ),

      // Kept so existing links and bookmarks to the old landing URL still work.
      GoRoute(
        path: '/landing',
        redirect: (context, state) => '/',
      ),

      // Login route (no shell). `invite` pre-fills the invite code and `mode`
      // opens straight on the sign-up form, so an invite link needs no typing.
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginScreen(
          initialInviteCode: state.uri.queryParameters['invite'] ?? '',
          startOnSignUp: state.uri.queryParameters['mode'] == 'signup',
        ),
      ),

      GoRoute(
        path: '/device-login',
        builder: (context, state) => const DeviceLoginScreen(),
      ),
      GoRoute(
        path: '/device',
        builder: (context, state) => const DeviceCodeEntryScreen(),
      ),
      GoRoute(
        path: '/device-login/:code',
        builder: (context, state) => DeviceApprovalScreen(
          deviceCode: state.pathParameters['code'] ?? '',
        ),
      ),

      // Personal invite link: opens sign-up with the code filled in.
      GoRoute(
        path: '/i/:code',
        redirect: (context, state) =>
            '/login?invite=${state.pathParameters['code']}&mode=signup',
      ),

      // Group invite link (public: the visitor may not have an account yet).
      GoRoute(
        path: '/join/:code',
        builder: (context, state) => JoinGroupScreen(
          joinCode: state.pathParameters['code'] ?? '',
          inviteCode: state.uri.queryParameters['invite'] ?? '',
        ),
      ),

      // Invite-code prompt for a session whose account is not usable yet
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
          // Same importer pointed at a group that already exists: only the
          // rows it has not seen get added.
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
          // Many expenses at once, from JSON any chatbot can produce.
          GoRoute(
            path: '/bulk-add',
            builder: (context, state) => const BulkImportScreen(),
          ),
          GoRoute(
            path: '/event/:eventId/bulk-add',
            builder: (context, state) => BulkImportScreen(
              eventId: state.pathParameters['eventId'],
            ),
          ),
          // A bank statement, read on the device and previewed through the
          // same bulk import as everything else.
          GoRoute(
            path: '/import-statement',
            builder: (context, state) => const StatementImportScreen(),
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
            path: '/expense/:expenseId/edit-shared/:eventId',
            builder: (context, state) => ShareBillScreen(
              contextType: 'event',
              contextId: state.pathParameters['eventId'],
              expenseId: state.pathParameters['expenseId'],
            ),
          ),
          GoRoute(
            path: '/expense/:expenseId/edit',
            builder: (context, state) => CreateExpenseScreen(
              expenseId: state.pathParameters['expenseId'],
            ),
          ),
          // Subscriptions and anything else that repeats. /new takes an
          // optional group so it can be reached from inside one.
          GoRoute(
            path: '/recurring',
            builder: (context, state) => const RecurringScreen(),
          ),
          GoRoute(
            path: '/recurring/new',
            builder: (context, state) => CreateRecurringScreen(
              eventId: state.uri.queryParameters['eventId'],
            ),
          ),
          GoRoute(
            path: '/activity',
            builder: (context, state) => const ActivityScreen(),
          ),
          GoRoute(
            path: '/cards',
            builder: (context, state) => const CardsScreen(),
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
