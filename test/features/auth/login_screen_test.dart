import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/catalog/application/day_pass_providers.dart';
import 'package:triptel/features/catalog/data/models/day_pass_quote.dart';
import 'package:triptel/features/catalog/data/day_pass_api.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/data/auth_api.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';
import 'package:triptel/features/auth/data/models/current_user.dart';
import 'package:triptel/features/auth/presentation/auth_widgets.dart';
import 'package:triptel/features/auth/presentation/login_screen.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/catalog/data/catalog_api.dart';
import 'package:triptel/features/catalog/data/models/country.dart';
import 'package:triptel/features/catalog/data/models/destination.dart';
import 'package:triptel/features/catalog/data/models/featured_package.dart';
import 'package:triptel/features/catalog/data/models/product.dart';
import 'package:triptel/core/storage/secure_store.dart';
import 'package:triptel/features/checkout/presentation/checkout_review_screen.dart';
import 'package:triptel/features/support/application/support_providers.dart';
import 'package:triptel/features/support/data/models/support_attachment.dart';
import 'package:triptel/features/support/data/models/support_category.dart';
import 'package:triptel/features/support/data/models/support_ticket.dart';
import 'package:triptel/features/support/data/support_api.dart';
import 'secure_storage_test_mock.dart';

/// FR-F06b: a quote for whatever was asked (the price isn't under test).
class _FakeDayPassApi implements DayPassApi {
  final asked = <({String id, int days})>[];

  @override
  Future<DayPassQuote> quote(String productId, int days) async {
    asked.add((id: productId, days: days));
    return DayPassQuote(
        productId: productId,
        days: days,
        totalDataGb: 3.91,
        retailPrice: const Money(1104));
  }
}

class _FakeCatalogApi implements CatalogApi {
  _FakeCatalogApi(this.product);
  final Product product;
  String? lastProductId;

  @override
  Future<List<Country>> getCountries(
          {String? search, bool popularOnly = false}) =>
      throw UnimplementedError();

  @override
  Future<List<String>> getCoverageCountries(String iso2) =>
      throw UnimplementedError();

  @override
  Future<Destination> getDestination(String slug) => throw UnimplementedError();

  @override
  Future<List<FeaturedPackage>> getFeaturedPackages() =>
      throw UnimplementedError();

  @override
  Future<Product> getProduct(String productId) async {
    lastProductId = productId;
    return product;
  }
}

/// FR-C909: a minimal fake for the sign-in-time guest-chat claim.
class _FakeSupportApi implements SupportApi {
  int claimGuestTicketsCalls = 0;
  String? lastClaimedGuestToken;

  @override
  Future<int> claimGuestTickets(String guestToken) async {
    claimGuestTicketsCalls++;
    lastClaimedGuestToken = guestToken;
    return 1;
  }

  @override
  Future<SupportTicket> createTicket({
    required String subject,
    required String body,
    required String category,
    List<String> filePaths = const [],
  }) =>
      throw UnimplementedError();

  @override
  Future<List<SupportTicket>> getTickets() => throw UnimplementedError();

  @override
  Future<SupportTicket> getTicket(String id) => throw UnimplementedError();

  @override
  Future<SupportTicket> replyToTicket(
    String id, {
    required String body,
    List<String> filePaths = const [],
    String? sharedOrderId,
    String? sharedProductId,
  }) =>
      throw UnimplementedError();

  @override
  Future<SupportTicket> closeTicket(String id) => throw UnimplementedError();

  @override
  Future<Uint8List> downloadAttachment(SupportAttachment attachment) =>
      throw UnimplementedError();

  @override
  Future<List<SupportCategory>> getCategories() => throw UnimplementedError();

  @override
  Future<String> startGuestSession() => throw UnimplementedError();

  @override
  Future<SupportTicket> createGuestTicket({
    required String guestToken,
    required String subject,
    required String body,
    required String category,
    String? guestEmail,
    String? sharedProductId,
    List<String> filePaths = const [],
  }) =>
      throw UnimplementedError();

  @override
  Future<SupportTicket> replyToGuestTicket(
    String id, {
    required String guestToken,
    required String body,
    String? sharedProductId,
    List<String> filePaths = const [],
  }) =>
      throw UnimplementedError();

  @override
  Future<SupportTicket> getGuestTicket(String id,
          {required String guestToken}) =>
      throw UnimplementedError();
}

final _noGoogleBootstrap = BootstrapData(
  settings: const PublicSettings(
    platformName: 'Triptel',
    maintenanceMode: false,
    defaultCurrency: 'EUR',
  ),
  rates: const [],
  languages: const [],
  fromCache: false,
);

class _FakeAuthApi implements AuthApi {
  _FakeAuthApi({this.error});
  final ApiException? error;

  @override
  Future<AuthToken> register({
    required String email,
    required String username,
    required String password,
    String? phone,
    String? fullName,
    String? referralCode,
  }) =>
      throw UnimplementedError();

  @override
  Future<AuthToken> login(
      {required String emailOrUsername, required String password}) async {
    if (error != null) throw error!;
    return AuthToken(
      accessToken: 'jwt-abc',
      tokenType: 'bearer',
      role: 'USER',
      userId: 'u-1',
      username: emailOrUsername,
      mustChangePassword: false,
    );
  }

  @override
  Future<AuthToken> loginWithGoogle({required String credential}) =>
      throw UnimplementedError();

  @override
  Future<void> forgotPassword({required String email}) =>
      throw UnimplementedError();

  @override
  Future<void> changePassword(
          {required String currentPassword, required String newPassword}) =>
      throw UnimplementedError();

  @override
  Future<CurrentUser> fetchCurrentUser() => throw UnimplementedError();

  @override
  Future<void> updatePhone(String phone) => throw UnimplementedError();
}

Widget _testApp(
    {AuthApi? authApi,
    CatalogApi? catalogApi,
    SupportApi? supportApi,
    DayPassApi? dayPassApi}) {
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
          path: '/register',
          builder: (context, state) => const Text('register-placeholder')),
      GoRoute(
          path: '/home',
          builder: (context, state) => const Text('home-placeholder')),
      GoRoute(
          path: '/forgot-password',
          builder: (context, state) =>
              const Text('forgot-password-placeholder')),
      GoRoute(
          path: '/suspended',
          builder: (context, state) => const Text('suspended-placeholder')),
      GoRoute(
          path: '/checkout/review',
          builder: (context, state) {
            final args = state.extra as CheckoutReviewArgs;
            return Text('checkout-review:${args.product.id}:'
                '${args.countryName}:${args.initialDiscountCode}'
                '${args.dayPass == null ? '' : ':days=${args.dayPass!.days}'}');
          }),
    ],
  );

  return ProviderScope(
    overrides: [
      bootstrapProvider.overrideWith((ref) async => _noGoogleBootstrap),
      if (authApi != null) authApiProvider.overrideWithValue(authApi),
      if (catalogApi != null) catalogApiProvider.overrideWithValue(catalogApi),
      if (supportApi != null) supportApiProvider.overrideWithValue(supportApi),
      if (dayPassApi != null) dayPassApiProvider.overrideWithValue(dayPassApi),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    installFakeSecureStorage();
  });

  testWidgets('signs in with valid credentials and navigates to /home',
      (tester) async {
    await tester.pumpWidget(_testApp(authApi: _FakeAuthApi()));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('login-email-or-username')), 'salman2033');
    await tester.enterText(
        find.byKey(const ValueKey('login-password')), 'password');

    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('home-placeholder'), findsOneWidget);
  });

  testWidgets('shows a client-side error when a field is empty',
      (tester) async {
    await tester.pumpWidget(_testApp(authApi: _FakeAuthApi()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pump();

    expect(find.text('Enter your email/username and password'), findsOneWidget);
    expect(find.text('home-placeholder'), findsNothing);
  });

  testWidgets('shows the real 401 error and stays on the form', (tester) async {
    await tester.pumpWidget(
      _testApp(
        authApi: _FakeAuthApi(
          error: const ApiException(
              statusCode: 401, message: 'Invalid email/username or password'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('login-email-or-username')), 'salman2033');
    await tester.enterText(
        find.byKey(const ValueKey('login-password')), 'wrong');

    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Invalid email/username or password'), findsOneWidget);
    expect(find.text('home-placeholder'), findsNothing);
  });

  testWidgets(
      'navigates to /suspended on a real 403 Account suspended (FR-109)', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testApp(
          authApi: _FakeAuthApi(
              error: const ApiException(
                  statusCode: 403, message: 'Account suspended'))),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('login-email-or-username')), 'salman2033');
    await tester.enterText(
        find.byKey(const ValueKey('login-password')), 'password');

    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('suspended-placeholder'), findsOneWidget);
    expect(find.text('home-placeholder'), findsNothing);
  });

  testWidgets(
      'FR-106: a pending purchase persisted before login resumes checkout '
      'instead of landing on Home', (tester) async {
    SharedPreferences.setMockInitialValues({
      'checkout.pendingPurchase': jsonEncode({
        'productId': 'prod-1',
        'countryName': 'Japan',
        'discountCode': 'WELCOME',
      }),
    });
    final catalogApi = _FakeCatalogApi(Product(
      id: 'prod-1',
      countryId: 1,
      titleEn: 'Japan 1GB 7Days',
      dataAmountGb: 1,
      validityDays: 7,
      retailPrice: const Money(500),
      isUnlimited: false,
      isActive: true,
      isFeatured: false,
    ));
    await tester
        .pumpWidget(_testApp(authApi: _FakeAuthApi(), catalogApi: catalogApi));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('login-email-or-username')), 'salman2033');
    await tester.enterText(
        find.byKey(const ValueKey('login-password')), 'password');

    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();

    expect(catalogApi.lastProductId, 'prod-1');
    expect(find.text('checkout-review:prod-1:Japan:WELCOME'), findsOneWidget);
    expect(find.text('home-placeholder'), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('checkout.pendingPurchase'), isNull);
  });

  testWidgets(
      'FR-F06b: a custom-days Day Pass persisted before login resumes with '
      'a fresh quote for those days', (tester) async {
    SharedPreferences.setMockInitialValues({
      'checkout.pendingPurchase': jsonEncode({
        'productId': 'prod-1',
        'countryName': 'Japan',
        'dayPassDays': 8,
      }),
    });
    final catalogApi = _FakeCatalogApi(Product(
      id: 'prod-1',
      countryId: 1,
      titleEn: 'Japan 3.42GB 7Days',
      dataAmountGb: 3.42,
      validityDays: 7,
      retailPrice: const Money(966),
      isUnlimited: false,
      isActive: true,
      isFeatured: false,
      supplierPeriodNum: 7,
    ));
    final dayPass = _FakeDayPassApi();
    await tester.pumpWidget(_testApp(
        authApi: _FakeAuthApi(), catalogApi: catalogApi, dayPassApi: dayPass));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('login-email-or-username')), 'salman2033');
    await tester.enterText(
        find.byKey(const ValueKey('login-password')), 'password');
    await tester.ensureVisible(find.byKey(const ValueKey('login-submit')));
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();

    expect(dayPass.asked, [(id: 'prod-1', days: 8)]);
    expect(
        find.text('checkout-review:prod-1:Japan:null:days=8'), findsOneWidget);
  });

  testWidgets(
      'FR-C909: a stored guest chat token is claimed into the account on '
      'sign-in, then cleared', (tester) async {
    await SecureStore().saveGuestToken('guest-token-1');
    await SecureStore().saveGuestTicketId('guest-ticket-1');
    final supportApi = _FakeSupportApi();
    await tester
        .pumpWidget(_testApp(authApi: _FakeAuthApi(), supportApi: supportApi));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('login-email-or-username')), 'salman2033');
    await tester.enterText(
        find.byKey(const ValueKey('login-password')), 'password');

    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    // The claim is fire-and-forget (never awaited by navigateAfterAuth) --
    // give its own async hops (secure storage reads/writes, the fake API
    // call) a few more event-loop turns to actually finish.
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('home-placeholder'), findsOneWidget);
    expect(supportApi.claimGuestTicketsCalls, 1);
    expect(supportApi.lastClaimedGuestToken, 'guest-token-1');
    expect(await SecureStore().readGuestToken(), isNull);
    expect(await SecureStore().readGuestTicketId(), isNull);
  });

  testWidgets(
      'FR-C909: signing in with no stored guest token never calls claim',
      (tester) async {
    final supportApi = _FakeSupportApi();
    await tester
        .pumpWidget(_testApp(authApi: _FakeAuthApi(), supportApi: supportApi));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('login-email-or-username')), 'salman2033');
    await tester.enterText(
        find.byKey(const ValueKey('login-password')), 'password');

    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('home-placeholder'), findsOneWidget);
    expect(supportApi.claimGuestTicketsCalls, 0);
  });

  testWidgets('navigates to /register via the secondary link', (tester) async {
    await tester.pumpWidget(_testApp(authApi: _FakeAuthApi()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();

    expect(find.text('register-placeholder'), findsOneWidget);
  });

  testWidgets('navigates to /forgot-password via the Forgot password? link',
      (tester) async {
    await tester.pumpWidget(_testApp(authApi: _FakeAuthApi()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('login-forgot-password')));
    await tester.pumpAndSettle();

    expect(find.text('forgot-password-placeholder'), findsOneWidget);
  });
  group('FR-F07 redesign', () {
    testWidgets('hero headline, field icons and the card form', (tester) async {
      await tester.pumpWidget(_testApp(authApi: _FakeAuthApi()));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('auth-hero')), findsOneWidget);
      expect(find.text('Welcome back,\ntraveller'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('auth-form-card')),
              matching: find.byKey(const ValueKey('login-submit'))),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('login-email-or-username')),
              matching: find.byIcon(Icons.alternate_email_rounded)),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('login-password')),
              matching: find.byIcon(Icons.lock_outline_rounded)),
          findsOneWidget);
    });

    testWidgets('the eye toggle shows and hides the password', (tester) async {
      await tester.pumpWidget(_testApp(authApi: _FakeAuthApi()));
      await tester.pumpAndSettle();

      bool obscured() => tester
          .widget<TextField>(find.byKey(const ValueKey('login-password')))
          .obscureText;
      expect(obscured(), isTrue);
      await tester.tap(find.byKey(const ValueKey('login-password-visibility')));
      await tester.pump();
      expect(obscured(), isFalse);
      await tester.tap(find.byKey(const ValueKey('login-password-visibility')));
      await tester.pump();
      expect(obscured(), isTrue);
    });

    testWidgets('fits a 360 dp phone at text scale 1.3 without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(
            size: Size(360, 780), textScaler: TextScaler.linear(1.3)),
        child: _testApp(authApi: _FakeAuthApi()),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('login-submit')));
      expect(tester.takeException(), isNull);
    });
    testWidgets('RTL: the hero badges mirror away from the logo pill',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: AuthHero(headline: 'Welcome back', subline: 'Sign in'),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final logo =
          tester.getRect(find.byKey(const ValueKey('auth-hero-logo-pill')));
      // RTL: the logo pill sits at the right (start) edge.
      expect(logo.center.dx, greaterThan(180));
      for (final icon in [
        Icons.flight_takeoff_rounded,
        Icons.sim_card_outlined,
        Icons.wifi_rounded,
      ]) {
        final badge = tester.getRect(find.byIcon(icon));
        expect(badge.overlaps(logo), isFalse, reason: '$icon');
      }
    });
  });
}
