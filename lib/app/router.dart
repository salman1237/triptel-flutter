import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/account/presentation/delete_account_screen.dart';
import '../features/account/presentation/account_screen.dart';
import '../features/account/presentation/profile_screen.dart';
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/set_password_screen.dart';
import '../features/auth/presentation/suspended_screen.dart';
import '../features/catalog/presentation/browse_screen.dart';
import '../features/catalog/presentation/destination_plans_screen.dart';
import '../features/catalog/presentation/home_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/checkout/presentation/checkout_review_screen.dart';
import '../features/compatibility/presentation/compatibility_intro_screen.dart';
import '../features/compatibility/presentation/compatibility_result_screen.dart';
import '../features/adapter/application/activation_code.dart';
import '../features/adapter/presentation/activation_input_screen.dart';
import '../features/adapter/presentation/adapter_screen.dart';
import '../features/adapter/presentation/download_profile_screen.dart';
import '../features/adapter/presentation/omapi_probe_screen.dart';
import '../features/compatibility/presentation/supported_devices_screen.dart';
import '../features/esims/presentation/esim_detail_screen.dart';
import '../features/referrals/presentation/refer_earn_screen.dart';
import '../features/esims/presentation/esim_receipt_screen.dart';
import '../features/esims/presentation/my_esims_screen.dart';
import '../features/guides/presentation/esim_setup_guide_screen.dart';
import '../features/guides/presentation/troubleshooting_screen.dart';
import '../features/kyc/presentation/kyc_screen.dart';
import '../features/auth/application/auth_providers.dart';
import '../features/auth/application/auth_state.dart';
import '../features/onboarding/application/welcome_providers.dart';
import '../features/onboarding/presentation/welcome_screen.dart';
import '../features/legal/presentation/legal_document_screen.dart';
import '../features/legal/presentation/legal_documents_screen.dart';
import '../features/support/presentation/new_ticket_screen.dart';
import '../features/support/presentation/report_problem_screen.dart';
import '../features/support/presentation/support_home_screen.dart';
import '../features/support/presentation/contact_support_screen.dart';
import '../features/support/presentation/faq_screen.dart';
import '../features/support/presentation/support_ticket_list_screen.dart';
import '../features/support/presentation/ticket_thread_screen.dart';
import '../features/tracking/presentation/tracking_screen.dart';
import '../features/wallet/presentation/ledger_screen.dart';
import '../features/wallet/presentation/manual_deposit_screen.dart';
import '../features/wallet/presentation/wallet_screen.dart';
import '../features/wallet/presentation/wallet_topup_screen.dart';
import '../features/withdrawals/presentation/add_payout_account_screen.dart';
import '../features/withdrawals/presentation/payout_accounts_screen.dart';
import '../features/withdrawals/presentation/withdrawal_history_screen.dart';
import '../features/withdrawals/presentation/withdrawal_receipt_screen.dart';
import '../features/withdrawals/presentation/withdrawal_request_screen.dart';
import '../features/adapter_order/presentation/adapter_order_screen.dart';
import '../features/guides/presentation/video_tutorial_screen.dart';
import 'app_shell.dart';
import 'swipeable_branches.dart';
import 'back_guards.dart';

/// FR-004/FR-R03's 5-tab shell, one branch per tab so each keeps its own navigation
/// stack (Architecture.md: `go_router` `StatefulShellRoute`). The top-level
/// `/track/:token` route is FR-007's deep-link target.
final appRouter = GoRouter(
  initialLocation: '/home',
  // FR-R04 / FR-G02: a launch that lands on Home while signed out sees the
  // video welcome first, once per cold start. Only '/home' is redirected, so
  // a deep link (e.g. /track/<token>) opens straight through; the stored-
  // session flag is loaded before the router is shown (BootstrapGate waits
  // for it).
  redirect: (context, state) {
    if (state.matchedLocation != '/home') return null;
    final container = ProviderScope.containerOf(context, listen: false);
    return shouldShowWelcome(
      storedSessionAtLaunch:
          container.read(storedSessionAtLaunchProvider).valueOrNull,
      signedInNow:
          container.read(authNotifierProvider).valueOrNull is AuthAuthenticated,
      dismissed: container.read(welcomeDismissedProvider),
    )
        ? '/welcome'
        : null;
  },
  routes: [
    GoRoute(
      path: '/welcome',
      builder: (context, state) =>
          const ExitConfirmBackGuard(child: WelcomeScreen()),
    ),
    GoRoute(
      path: '/track/:token',
      builder: (context, state) => HomeFallbackBackGuard(
          child: TrackingScreen(token: state.pathParameters['token']!)),
    ),
    GoRoute(
        path: '/register',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: RegisterScreen())),
    GoRoute(
        path: '/login',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: LoginScreen())),
    GoRoute(
        path: '/forgot-password',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: ForgotPasswordScreen())),
    GoRoute(
        path: '/set-password',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: SetPasswordScreen())),
    // FR-G19: self-service account deletion (Google Play requirement).
    GoRoute(
        path: '/account/delete',
        builder: (context, state) => const DeleteAccountScreen()),
    GoRoute(
        path: '/suspended',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: SuspendedScreen())),
    // FR-R19: the intro (p20); "Check My Device" opens FR-951's result.
    // FR-G08: one bundled video tutorial, full screen.
    GoRoute(
        path: '/support/tutorials/:id',
        builder: (context, state) => HomeFallbackBackGuard(
            child:
                VideoTutorialScreen(tutorialId: state.pathParameters['id']!))),
    // FR-G07: order the Triptel eSIM adapter (from Home's FR-G06 card).
    GoRoute(
        path: '/adapter-order',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: AdapterOrderScreen())),
    GoRoute(
        path: '/compatibility',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: CompatibilityIntroScreen())),
    GoRoute(
        path: '/compatibility/result',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: CompatibilityResultScreen())),
    GoRoute(
        path: '/compatibility/devices',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: SupportedDevicesScreen())),
    GoRoute(
        path: '/adapter/omapi-probe',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: OmapiProbeScreen())),
    GoRoute(
        path: '/adapter/activation-input',
        builder: (context, state) => HomeFallbackBackGuard(
            child: ActivationInputScreen(deviceId: (state.extra as int?)))),
    GoRoute(
        path: '/adapter/usb',
        builder: (context, state) =>
            const HomeFallbackBackGuard(child: AdapterScreen())),
    GoRoute(
      path: '/adapter/download',
      builder: (context, state) {
        final extra = state.extra as ({int deviceId, ActivationCode code});
        return HomeFallbackBackGuard(
            child: DownloadProfileScreen(
                deviceId: extra.deviceId, code: extra.code));
      },
    ),
    // FR-R06: full-screen package browser; `?tab=countries|regional|global`.
    GoRoute(
      path: '/browse',
      builder: (context, state) => HomeFallbackBackGuard(
          child: BrowseScreen(
              initialTab:
                  BrowseTab.fromQuery(state.uri.queryParameters['tab']))),
    ),
    GoRoute(
      path: '/explore/:slug',
      builder: (context, state) => HomeFallbackBackGuard(
          child: DestinationPlansScreen(slug: state.pathParameters['slug']!)),
    ),
    GoRoute(
      path: '/checkout/review',
      builder: (context, state) => HomeFallbackBackGuard(
          child:
              CheckoutReviewScreen(args: state.extra! as CheckoutReviewArgs)),
    ),
    GoRoute(
      path: '/my-esims/:id',
      builder: (context, state) => HomeFallbackBackGuard(
          child: EsimDetailScreen(esimId: state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/my-esims/:id/print',
      builder: (context, state) => HomeFallbackBackGuard(
          child: EsimReceiptScreen(esimId: state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/my-esims/:id/report-problem',
      builder: (context, state) => HomeFallbackBackGuard(
          child: ReportProblemScreen(args: state.extra! as ReportProblemArgs)),
    ),
    GoRoute(
      path: '/wallet/history',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: LedgerScreen()),
    ),
    GoRoute(
      path: '/wallet/topup',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: WalletTopupScreen()),
    ),
    GoRoute(
      path: '/wallet/manual-deposit',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: ManualDepositScreen()),
    ),
    GoRoute(
      path: '/wallet/withdraw',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: WithdrawalRequestScreen()),
    ),
    GoRoute(
      path: '/wallet/withdraw/accounts',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: PayoutAccountsScreen()),
    ),
    GoRoute(
      path: '/wallet/withdraw/accounts/add',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: AddPayoutAccountScreen()),
    ),
    GoRoute(
      path: '/wallet/withdraw/history',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: WithdrawalHistoryScreen()),
    ),
    GoRoute(
      path: '/wallet/withdraw/:id/receipt',
      builder: (context, state) => HomeFallbackBackGuard(
          child: WithdrawalReceiptScreen(
              withdrawalId: state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/refer',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: ReferEarnScreen()),
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: ProfileScreen()),
    ),
    GoRoute(
      path: '/kyc',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: KycScreen()),
    ),
    GoRoute(
      path: '/support',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: SupportTicketListScreen()),
    ),
    GoRoute(
      path: '/support/new',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: NewTicketScreen()),
    ),
    GoRoute(
      // FR-C905: Home's "Chat with Support" compose-first entry when no
      // ticket is open yet -- distinct from '/support/new' (FR-1102's
      // formal category/subject/body ticket form).
      path: '/support/chat',
      builder: (context, state) => HomeFallbackBackGuard(
          child: TicketThreadScreen(
              initialDraft: state.uri.queryParameters['draft'])),
    ),
    GoRoute(
      // FR-C908: a signed-out customer's guest chat -- compose-first (no
      // active guest ticket id stored yet) or resume one. Declared before
      // '/support/:id' so the static 'guest' segment isn't swallowed by
      // that dynamic route, same reasoning as '/support/chat' above.
      path: '/support/guest',
      builder: (context, state) => HomeFallbackBackGuard(
          child: TicketThreadScreen(
              isGuest: true, initialDraft: state.uri.queryParameters['draft'])),
    ),
    // FR-R23: FAQs (p21); before '/support/:id' like the others.
    GoRoute(
      path: '/support/faq',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: FaqScreen()),
    ),
    // FR-R20: Contact Support (p22); before '/support/:id' like the others.
    GoRoute(
      path: '/support/contact',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: ContactSupportScreen()),
    ),
    GoRoute(
      path: '/support/guest/:id',
      builder: (context, state) => HomeFallbackBackGuard(
          child: TicketThreadScreen(
              ticketId: state.pathParameters['id']!,
              isGuest: true,
              initialDraft: state.uri.queryParameters['draft'])),
    ),
    GoRoute(
      path: '/support/:id',
      builder: (context, state) => HomeFallbackBackGuard(
          child: TicketThreadScreen(
              ticketId: state.pathParameters['id']!,
              initialDraft: state.uri.queryParameters['draft'])),
    ),
    GoRoute(
      path: '/guides/esim-setup-guide',
      // FR-R11: the old link redirects to the new guide.
      redirect: (context, state) => '/guides/install',
    ),
    // FR-R11: the install guide (p17 overview, p18 step-by-step).
    GoRoute(
      path: '/guides/install',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: EsimSetupGuideScreen()),
    ),
    GoRoute(
      path: '/guides/install/steps',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: InstallGuideStepsScreen()),
    ),
    // FR-R18: troubleshooting (p19) and one issue's fix steps.
    GoRoute(
      path: '/troubleshooting',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: TroubleshootingScreen()),
    ),
    GoRoute(
      path: '/troubleshooting/:id',
      builder: (context, state) => HomeFallbackBackGuard(
          child:
              TroubleshootingIssueScreen(issueId: state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/legal',
      builder: (context, state) =>
          const HomeFallbackBackGuard(child: LegalDocumentsScreen()),
    ),
    GoRoute(
      path: '/legal/:slug',
      builder: (context, state) => HomeFallbackBackGuard(
          child: LegalDocumentScreen(slug: state.pathParameters['slug']!)),
    ),
    // FR-G18: the push-notification inbox (Home bell, tapped pushes).
    GoRoute(
      path: '/notifications',
      builder: (context, state) => const NotificationsScreen(),
    ),
    StatefulShellRoute(
      builder: (context, state, navigationShell) =>
          AppShell(navigationShell: navigationShell),
      // FR-G16: tabs live in a swipeable PageView instead of an IndexedStack.
      navigatorContainerBuilder: (context, navigationShell, children) =>
          SwipeableBranches(
              navigationShell: navigationShell, children: children),
      branches: [
        StatefulShellBranch(
          // FR-G16: built up front, so swiping into a tab that was never
          // opened shows it instead of a blank page.
          preload: true,
          routes: [
            GoRoute(
                path: '/home', builder: (context, state) => const HomeScreen())
          ],
        ),
        StatefulShellBranch(
          // FR-G16: built up front, so swiping into a tab that was never
          // opened shows it instead of a blank page.
          preload: true,
          routes: [
            GoRoute(
                path: '/my-esims',
                builder: (context, state) => const MyEsimsScreen()),
          ],
        ),
        StatefulShellBranch(
          // FR-G16: built up front, so swiping into a tab that was never
          // opened shows it instead of a blank page.
          preload: true,
          routes: [
            GoRoute(
                path: '/wallet',
                builder: (context, state) => const WalletScreen())
          ],
        ),
        StatefulShellBranch(
          // FR-G16: built up front, so swiping into a tab that was never
          // opened shows it instead of a blank page.
          preload: true,
          routes: [
            GoRoute(
                path: '/support-home',
                builder: (context, state) => const SupportHomeScreen()),
          ],
        ),
        StatefulShellBranch(
          // FR-G16: built up front, so swiping into a tab that was never
          // opened shows it instead of a blank page.
          preload: true,
          routes: [
            GoRoute(
                path: '/account',
                builder: (context, state) => const AccountScreen())
          ],
        ),
      ],
    ),
  ],
);
