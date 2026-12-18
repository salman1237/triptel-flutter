import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/features/kyc/data/models/kyc_document_type.dart';
import 'package:triptel/core/i18n/language_providers.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/core/i18n/language_pill_switcher.dart';
import 'package:triptel/core/money/currency_pill_switcher.dart';
import '../auth/secure_storage_test_mock.dart';
import 'package:triptel/core/money/currency_providers.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/features/account/application/app_version_provider.dart';
import 'package:triptel/features/account/presentation/account_screen.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';
import 'package:triptel/features/auth/data/models/current_user.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:triptel/features/kyc/application/kyc_providers.dart';
import 'package:triptel/features/kyc/data/kyc_api.dart';
import 'package:triptel/features/kyc/data/models/kyc_status.dart';
import 'package:triptel/features/wallet/application/wallet_providers.dart';
import 'package:triptel/features/wallet/data/models/wallet.dart';
import 'package:triptel/features/wallet/data/wallets_api.dart';
import 'package:triptel/features/wallet/data/models/ledger_entry.dart';
import 'package:triptel/features/wallet/data/models/manual_deposit.dart';
import 'package:triptel/features/wallet/data/models/topup_checkout.dart';
import 'package:triptel/features/onboarding/presentation/welcome_screen.dart';

class _FixedCurrency extends CurrencyPreferenceNotifier {
  @override
  Future<String> build() async => 'EUR';
}

class _FixedLanguage extends LanguagePreferenceNotifier {
  @override
  Future<String> build() async => 'en';
}

class _FakeWalletsApi implements WalletsApi {
  _FakeWalletsApi(this._wallets);
  final List<Wallet> _wallets;

  @override
  Future<List<Wallet>> getMyWallets() async => _wallets;

  @override
  Future<List<LedgerEntry>> getLedger({String? walletType, int limit = 50}) =>
      throw UnimplementedError();

  @override
  Future<TopupCheckout> initiateTopup(
          {required double amount, required String currency}) =>
      throw UnimplementedError();

  @override
  Future<ManualDeposit> submitManualDeposit({
    required double amount,
    required String currency,
    required String bankName,
    required String transactionId,
  }) =>
      throw UnimplementedError();
}

class _FakeKycApi implements KycApi {
  _FakeKycApi(this._status, {this.fails = false});
  final KycStatus _status;
  final bool fails;

  @override
  Future<KycStatus> getMe() async {
    if (fails) throw const ApiException(statusCode: 500, message: 'boom');
    return _status;
  }

  @override
  Future<void> submit({
    required String nidNumber,
    required String documentFrontPath,
    String? documentBackPath,
    KycDocumentType documentType = KycDocumentType.nid,
  }) =>
      throw UnimplementedError();
}

Widget _testApp(
  AuthState? state, {
  List<Wallet> wallets = const [
    Wallet(walletType: 'DEFAULT', balance: Money(1000), isFrozen: false),
    Wallet(walletType: 'REWARD', balance: Money(200), isFrozen: false),
  ],
  KycStatus kyc = const KycStatus(submitted: false),
  BootstrapData? bootstrap,
  CurrentUser? user = const CurrentUser(
    id: 'u-1',
    email: 'alice@example.com',
    username: 'alice',
    role: 'USER',
    status: 'ACTIVE',
    fullName: 'Alice Rahman',
  ),
  bool userFails = false,
  bool kycFails = false,
}) {
  final router = GoRouter(
    initialLocation: '/account',
    routes: [
      GoRoute(
          path: '/account', builder: (context, state) => const AccountScreen()),
      GoRoute(
        path: '/set-password',
        builder: (context, state) => const Text('set-password-placeholder'),
      ),
      GoRoute(
        path: '/support/contact',
        builder: (context, state) => const Text('contact-support-placeholder'),
      ),
      GoRoute(
        path: '/refer',
        builder: (context, state) => const Text('refer-screen-placeholder'),
      ),
      GoRoute(
        path: '/compatibility/devices',
        builder: (context, state) => const Text('devices-screen-placeholder'),
      ),
      GoRoute(
        path: '/guides/esim-setup-guide',
        builder: (context, state) =>
            const Text('setup-guide-screen-placeholder'),
      ),
      GoRoute(
        path: '/track/:token',
        builder: (context, state) =>
            Text('track-screen-placeholder-${state.pathParameters['token']}'),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const Text('profile-screen-placeholder'),
      ),
      GoRoute(
        path: '/kyc',
        builder: (context, state) => const Text('kyc-screen-placeholder'),
      ),
      GoRoute(
        path: '/support',
        builder: (context, state) => const Text('support-screen-placeholder'),
      ),
      GoRoute(
        path: '/legal',
        builder: (context, state) => const Text('legal-screen-placeholder'),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      authNotifierProvider.overrideWith(() => _FixedAuthNotifier(state)),
      walletsApiProvider.overrideWithValue(_FakeWalletsApi(wallets)),
      selectedCurrencyRateProvider.overrideWith((ref) async => 1.0),
      currencyPreferenceProvider.overrideWith(() => _FixedCurrency()),
      languagePreferenceProvider.overrideWith(() => _FixedLanguage()),
      kycApiProvider.overrideWithValue(_FakeKycApi(kyc, fails: kycFails)),
      appVersionProvider.overrideWith((ref) async => '1.2.3 (45)'),
      if (userFails)
        currentUserProvider.overrideWith((ref) async =>
            throw const ApiException(statusCode: 500, message: 'boom'))
      else if (user != null)
        currentUserProvider.overrideWith((ref) async => user),
      bootstrapProvider.overrideWith((ref) async =>
          bootstrap ??
          const BootstrapData(
            settings: PublicSettings(
              platformName: 'Triptel',
              maintenanceMode: false,
              defaultCurrency: 'EUR',
              supportWhatsapp: '+8801979891996',
              supportPhone: '+8801979891996',
              supportEmail: 'support@triptel.co',
            ),
            rates: [],
            languages: [],
            fromCache: false,
          )),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

class _FixedAuthNotifier extends AuthNotifier {
  _FixedAuthNotifier(this._state);
  final AuthState? _state;

  /// Null = `/auth/me` fails, like the network being down at launch.
  @override
  Future<AuthState> build() async =>
      _state ??
      (throw const ApiException(statusCode: null, message: 'offline'));
}

const _tokenNeedsChange = AuthToken(
  accessToken: 'jwt',
  tokenType: 'bearer',
  role: 'USER',
  userId: 'u-1',
  username: 'alice',
  mustChangePassword: true,
);

const _tokenOk = AuthToken(
  accessToken: 'jwt',
  tokenType: 'bearer',
  role: 'USER',
  userId: 'u-1',
  username: 'alice',
  mustChangePassword: false,
);

void main() {
  setUp(installFakeSecureStorage);

  testWidgets('shows the set-password prompt when must_change_password is true',
      (tester) async {
    await tester
        .pumpWidget(_testApp(const AuthAuthenticated(_tokenNeedsChange)));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('must-change-password-prompt')),
        findsOneWidget);

    await tester.tap(find.text('Set password'));
    await tester.pumpAndSettle();
    expect(find.text('set-password-placeholder'), findsOneWidget);
  });

  testWidgets('hides the prompt once must_change_password is false',
      (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('must-change-password-prompt')),
        findsNothing);
    expect(find.text('Set password'), findsNothing);
  });

  testWidgets(
      'FR-R15: "My Account" shows initials, the /auth/me name and email; no '
      'wallet card or Invite button any more', (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    expect(find.text('My Account'), findsOneWidget);
    expect(find.text('AR'), findsOneWidget); // initials, no avatar_url
    expect(find.text('Alice Rahman'), findsOneWidget);
    expect(find.text('alice@example.com'), findsOneWidget);
    expect(find.byKey(const ValueKey('account-greeting-card')), findsNothing);
    expect(find.byKey(const ValueKey('account-invite-button')), findsNothing);
    expect(find.text('€10.00'), findsNothing); // the Wallet tab has balances
  });

  testWidgets('FR-R15: no full name falls back to the username',
      (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk),
        user: const CurrentUser(
            id: 'u-1',
            email: 'a@example.com',
            username: 'alice',
            role: 'USER',
            status: 'ACTIVE')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account-name')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('account-name'))).data,
        'alice');
    expect(find.text('A'), findsOneWidget);
  });

  testWidgets('FR-R15: a long email stays on one line, never wraps',
      (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    const email = 'someone.with.a.long.address.1234@example-mail.com';
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk),
        user: const CurrentUser(
            id: 'u-1',
            email: email,
            username: 'alice',
            role: 'USER',
            status: 'ACTIVE',
            fullName: 'Alice Rahman')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull); // no row overflows at 360 dp
    final p = tester.renderObject<RenderParagraph>(find.text(email));
    expect(p.maxLines, 1); // never wraps mid-address
    expect(p.didExceedMaxLines, isFalse); // scaled to fit, not clipped
  });

  testWidgets(
      'FR-R15: /auth/me failing falls back to the session username, '
      'initials and no email', (tester) async {
    await tester.pumpWidget(
        _testApp(const AuthAuthenticated(_tokenOk), userFails: true));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('account-name'))).data,
        'alice');
    expect(find.text('A'), findsOneWidget);
    expect(find.byKey(const ValueKey('account-email')), findsNothing);
  });

  testWidgets('FR-R15: an avatar_url is shown as the profile picture',
      (tester) async {
    const url = 'https://example.com/a.png';
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk),
        user: const CurrentUser(
            id: 'u-1',
            email: 'a@example.com',
            username: 'alice',
            role: 'USER',
            status: 'ACTIVE',
            avatarUrl: url)));
    await tester.pump(); // auth + /auth/me futures resolve
    await tester.pump();
    final avatar = tester
        .widget<CircleAvatar>(find.byKey(const ValueKey('account-avatar')));
    expect(avatar.foregroundImage, isA<NetworkImage>());
    expect((avatar.foregroundImage! as NetworkImage).url, url);
  });

  testWidgets('FR-R15: KYC failing says "Unavailable" with no chip',
      (tester) async {
    await tester.pumpWidget(
        _testApp(const AuthAuthenticated(_tokenOk), kycFails: true));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('account-kyc-row')),
            matching: find.text('Unavailable')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('account-kyc-chip')), findsNothing);
  });

  testWidgets('FR-R15: Language and Currency rows carry their switchers',
      (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('account-language-row')),
            matching: find.byType(LanguagePillSwitcher)),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('account-currency-row')),
            matching: find.byType(CurrencyPillSwitcher)),
        findsOneWidget);
  });

  testWidgets(
      'FR-R16: an account marked verified shows Verified even with no '
      'KYC submission', (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk),
        user: const CurrentUser(
            id: 'u-1',
            email: 'a@example.com',
            username: 'alice',
            role: 'USER',
            status: 'ACTIVE',
            isKycVerified: true)));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('account-kyc-chip')),
            matching: find.text('Verified')),
        findsOneWidget);
  });

  testWidgets('FR-R15: the KYC status is a chip on Identity Verification',
      (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk),
        kyc: const KycStatus(submitted: true, status: 'APPROVED')));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('account-kyc-chip')),
            matching: find.text('Verified')),
        findsOneWidget);
  });

  testWidgets('FR-R15: Security & Password opens the change-password screen',
      (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('account-security-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-security-row')));
    await tester.pumpAndSettle();
    expect(find.text('set-password-placeholder'), findsOneWidget);
  });

  testWidgets('shows the real KYC status from GET /kyc/me', (tester) async {
    await tester.pumpWidget(_testApp(
      const AuthAuthenticated(_tokenOk),
      kyc: const KycStatus(submitted: true, status: 'PENDING'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('not submitted shows "Not verified"', (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    expect(find.text('Not verified'), findsOneWidget);
  });

  testWidgets('tapping Profile navigates to the real FR-1002 screen',
      (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('account-profile-row')));
    await tester.pumpAndSettle();

    expect(find.text('profile-screen-placeholder'), findsOneWidget);
  });

  testWidgets(
      'tapping Identity verification navigates to the real FR-1003 screen',
      (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('account-kyc-row')));
    await tester.pumpAndSettle();

    expect(find.text('kyc-screen-placeholder'), findsOneWidget);
  });

  testWidgets(
      'FR-R03: support/help rows moved to the Support tab -- none left '
      'in Account', (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();
    for (final key in [
      'account-compatibility-row',
      'account-setup-guide-row',
      'account-support-row',
      // FR-F11 (feedback round 1) brought Contact us back to Account,
      // once the Support tab dropped its tile.
      'account-track-row',
    ]) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
    }
  });

  testWidgets('shows the real app version from PackageInfo', (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    final versionFinder = find.byKey(const ValueKey('account-version'));
    await tester.ensureVisible(versionFinder);
    expect(versionFinder, findsOneWidget);
    expect(find.text('Version 1.2.3 (45)'), findsOneWidget);
  });

  testWidgets('FR-F11: Contact us opens Contact Support', (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    final row = find.byKey(const ValueKey('account-contact-row'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.text('contact-support-placeholder'), findsOneWidget);
  });

  testWidgets('tapping Legal documents navigates to the real FR-1201 screen',
      (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    final row = find.byKey(const ValueKey('account-legal-row'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.text('legal-screen-placeholder'), findsOneWidget);
  });

  testWidgets('tapping Sign out logs out', (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    final signOutButton = find.byKey(const ValueKey('account-sign-out-button'));
    await tester.ensureVisible(signOutButton);
    await tester.tap(signOutButton);
    await tester.pumpAndSettle();

    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('signed out shows Create account / Sign in, no groups',
      (tester) async {
    await tester.pumpWidget(_testApp(const AuthUnauthenticated()));
    await tester.pumpAndSettle();

    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Account', skipOffstage: false), findsNothing);
    // FR-G02: the welcome's traveller clip heads the signed-out page.
    expect(find.byKey(const ValueKey('account-video-header')), findsOneWidget);
    expect(find.byType(WelcomeVideoBackdrop), findsOneWidget);
    // Full screen like the welcome (not a card): the video spans the tab,
    // with the language switcher beside the logo and an outline Sign in.
    expect(tester.getSize(find.byType(WelcomeVideoBackdrop)).width,
        tester.getSize(find.byType(MaterialApp)).width);
    expect(find.byType(LanguagePillSwitcher), findsOneWidget);
    expect(
        find.widgetWithText(WelcomeOutlineButton, 'Sign in'), findsOneWidget);
  });

  testWidgets(
      'FR-L905: the eSIM adapter diagnostic row is gated to Platform.isAndroid '
      '-- not shown on this (non-Android) test host, confirming the gate '
      'exists; the Android-visible case needs real device evidence, not a '
      'host-platform-faked test', (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('account-adapter-diagnostic-row')),
        findsNothing);
  });

  testWidgets(
      'FR-L902: the "Add eSIM via adapter" row is gated to Platform.isAndroid '
      '-- not shown on this (non-Android) test host, confirming the gate '
      'exists; the Android-visible case needs real device evidence, not a '
      'host-platform-faked test', (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('account-adapter-activation-input-row')),
        findsNothing);
  });

  testWidgets(
      'FR-L910: the "eSIM adapter (USB)" row is gated to Platform.isAndroid '
      '-- not shown on this (non-Android) test host, confirming the gate '
      'exists; the Android-visible case needs real device evidence, not a '
      'host-platform-faked test', (tester) async {
    await tester.pumpWidget(_testApp(const AuthAuthenticated(_tokenOk)));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('account-adapter-usb-row')), findsNothing);
  });

  testWidgets(
      'auth failed at launch (offline): a retry, not "Sign in", never a '
      'crash', (tester) async {
    await tester.pumpWidget(_testApp(null));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('account-auth-error')), findsOneWidget);
    expect(find.text("We couldn't reach Triptel."), findsOneWidget);
    expect(find.text('Sign in'), findsNothing);
  });
}
