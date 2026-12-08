import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';
import 'package:triptel/features/auth/data/models/current_user.dart';
import 'package:triptel/core/money/currency_providers.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/features/catalog/application/home_v2.dart';
import 'package:triptel/features/catalog/data/models/featured_package.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/catalog/data/models/country.dart';
import 'package:triptel/features/catalog/presentation/home_screen.dart';
import 'package:triptel/features/esims/application/esim_status_providers.dart';
import 'package:triptel/features/esims/application/my_esims_providers.dart';
import 'package:triptel/features/esims/data/models/esim_status.dart';
import 'package:triptel/features/esims/data/models/my_esim.dart';

const _countries = [
  Country(
    id: 107,
    iso2: 'JP',
    nameEn: 'Japan',
    isActive: true,
    slug: 'japan',
    flagUrl: 'https://flagcdn.com/w80/jp.png',
  ),
  Country(
      id: 18,
      iso2: 'BD',
      nameEn: 'Bangladesh',
      isActive: true,
      slug: 'bangladesh'),
];

class _FixedAuthNotifier extends AuthNotifier {
  _FixedAuthNotifier(this._state);
  final AuthState? _state;

  /// Null = `/auth/me` fails, like the network being down at launch.
  @override
  Future<AuthState> build() async =>
      _state ??
      (throw const ApiException(statusCode: null, message: 'offline'));
}

const _token = AuthToken(
  accessToken: 'jwt',
  tokenType: 'bearer',
  role: 'USER',
  userId: 'u-1',
  username: 'alice',
  mustChangePassword: false,
);

final _farPast = DateTime.utc(2020, 1, 1);
final _farFuture = DateTime.utc(2099, 1, 1);

MyEsim _esim({String id = 'esim-1', bool activated = true}) => MyEsim(
      id: id,
      orderNo: 'ORD-TEST-1',
      productTitle: 'Japan 1GB 7Days',
      dataAmountGb: 1,
      isUnlimited: false,
      validityDays: 7,
      iccid: '',
      lpaString: '',
      qrCodeData: '',
      smdpAddress: '',
      // Deliberately a stale 'RELEASED' even for a qualifying eSIM, mirroring
      // the real account this was verified against -- activeEsimForHomeCard
      // must key off activatedAt/expiresAt, never status.
      status: 'RELEASED',
      isMockFallback: false,
      createdAt: _farPast,
      activatedAt: activated ? _farPast : null,
      expiresAt: activated ? _farFuture : null,
      isBeneficiary: false,
    );

EsimStatus _status({String esimId = 'esim-1'}) => EsimStatus(
      esimId: esimId,
      orderNo: 'ORD-TEST-1',
      product: const EsimStatusProduct(
        title: 'Japan 1GB 7Days',
        validityDays: 7,
        isUnlimited: false,
        dataAmountGb: 1,
      ),
      iccid: '',
      lpaString: '',
      qrCodeData: '',
      smdpAddress: '',
      matchingId: null,
      esimStatus: 'ACTIVE',
      status: const EsimStatusInfo(
        label: 'Active',
        code: 1,
        isInstalled: true,
        isActivated: true,
        deviceModel: null,
      ),
      usage: const EsimUsageInfo(
        usedFormatted: '300.00 MB',
        allowanceMb: 1024,
        remainingMb: 724,
        remainingFormatted: '724.00 MB',
        usedPct: 30,
        isUnlimited: false,
      ),
      validity: EsimValidityInfo(
        days: 7,
        activatedAt: DateTime.utc(2026, 11, 1),
        expiresAt: DateTime.utc(2026, 11, 20),
        note: '',
      ),
      shareUrl: null,
      telemetry: const EsimTelemetryInfo(
          fetchedAt: null, error: null, available: true),
      history: const [],
      dailyBreakdown: const [],
    );

class _FixedCurrency extends CurrencyPreferenceNotifier {
  @override
  Future<String> build() async => 'EUR';
}

const _featured = FeaturedPackage(
  productId: 'p-global',
  title: 'Global139 10GB 30Days',
  retailPrice: Money(11172),
  dataAmountGb: 10,
  validityDays: 30,
  isUnlimited: false,
  countryCount: 127,
  countryIso2: 'GL-139',
  countryName: 'Global139',
  countrySlug: 'global139',
  flagUrl: null,
);

Widget _app({
  AsyncValue<List<Country>> popular =
      const AsyncData<List<Country>>(_countries),
  AuthState auth = const AuthUnauthenticated(),
  bool authFails = false,
  List<MyEsim> esims = const [],
  EsimStatus? status,
  List<FeaturedPackage> featured = const [],
  Map<String, Money?> fromPrices = const {},
  CurrentUser? user,
}) {
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
      GoRoute(
          path: '/my-esims',
          builder: (context, state) => const Text('my-esims-placeholder')),
      GoRoute(
        path: '/my-esims/:id',
        builder: (context, state) =>
            Text('esim-detail-placeholder-${state.pathParameters['id']}'),
      ),
      GoRoute(
          path: '/wallet',
          builder: (context, state) => const Text('wallet-placeholder')),
      GoRoute(
        path: '/explore/:slug',
        builder: (context, state) =>
            Text('plans-placeholder-${state.pathParameters['slug']}'),
      ),
      GoRoute(
        path: '/browse',
        builder: (context, state) => Text(
            'browse-placeholder-${state.uri.queryParameters['tab'] ?? ''}'),
      ),
      GoRoute(
        path: '/support/chat',
        builder: (context, state) => const Text('support-chat-placeholder'),
      ),
      GoRoute(
        path: '/support/guest',
        builder: (context, state) =>
            const Text('support-guest-chat-placeholder'),
      ),
      GoRoute(
        path: '/support/guest/:id',
        builder: (context, state) => Text(
            'support-guest-thread-placeholder-${state.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/support/:id',
        builder: (context, state) =>
            Text('support-thread-placeholder-${state.pathParameters['id']}'),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      popularCountriesProvider.overrideWith((ref) {
        return switch (popular) {
          AsyncData(:final value) => Future.value(value),
          AsyncError(:final error) => Future<List<Country>>.error(error),
          _ => Completer<List<Country>>().future,
        };
      }),
      allCountriesProvider.overrideWith((ref) async => _countries),
      authNotifierProvider
          .overrideWith(() => _FixedAuthNotifier(authFails ? null : auth)),
      myEsimsProvider.overrideWith((ref) async => esims),
      if (status != null)
        esimStatusProvider(status.esimId).overrideWith((ref) async => status),
      featuredPackagesProvider.overrideWith((ref) async => featured),
      for (final c in _countries)
        destinationFromPriceProvider(c.slug)
            .overrideWith((ref) async => fromPrices[c.slug]),
      currencyPreferenceProvider.overrideWith(_FixedCurrency.new),
      selectedCurrencyRateProvider.overrideWith((ref) async => 1.0),
      if (user != null) currentUserProvider.overrideWith((ref) async => user),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('FR-R05: popular destinations render as cards', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('home-destination-japan')), findsOneWidget);
    expect(find.text('Japan'), findsOneWidget);
    expect(find.text('Bangladesh'), findsOneWidget);
  });

  testWidgets('FR-R05: "From" is the real lowest price, in display currency',
      (tester) async {
    await tester.pumpWidget(_app(fromPrices: const {'japan': Money(499)}));
    await tester.pumpAndSettle();

    expect(find.text('From €4.99'), findsOneWidget);
    // Bangladesh's products didn't resolve to a price: no invented one.
    expect(find.textContaining('From'), findsOneWidget);
  });

  testWidgets('FR-R05: a popular card opens FR-204\'s plans screen',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-destination-japan')));
    await tester.pumpAndSettle();
    expect(find.text('plans-placeholder-japan'), findsOneWidget);
  });

  testWidgets('FR-R05: signed out greets "Hi there"', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Hi there 👋'), findsOneWidget);
    expect(find.text('Where are you traveling next?'), findsOneWidget);
  });

  testWidgets('FR-R05: signed in greets by the first name from /auth/me',
      (tester) async {
    await tester.pumpWidget(_app(
      auth: const AuthAuthenticated(_token),
      user: const CurrentUser(
        id: 'u-1',
        email: 'a@example.com',
        username: 'alice',
        role: 'USER',
        status: 'ACTIVE',
        fullName: 'Alice Smith',
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Hi, Alice 👋'), findsOneWidget);
  });

  testWidgets('FR-R05: the search pill opens Browse', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-search-entry')));
    await tester.pumpAndSettle();
    expect(find.text('browse-placeholder-'), findsOneWidget);
  });

  testWidgets('FR-R05: See All opens Browse', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('See All'));
    await tester.tap(find.text('See All'));
    await tester.pumpAndSettle();
    expect(find.text('browse-placeholder-'), findsOneWidget);
  });

  for (final tab in ['countries', 'regional', 'global']) {
    testWidgets('FR-R05: the $tab tile opens Browse on that tab',
        (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('home-category-$tab')));
      await tester.pumpAndSettle();
      expect(find.text('browse-placeholder-$tab'), findsOneWidget);
    });
  }

  testWidgets(
      'FR-R05: the featured banner quotes the real country count '
      'and opens that destination', (tester) async {
    await tester.pumpWidget(_app(featured: const [_featured]));
    await tester.pumpAndSettle();

    expect(find.text('Global eSIMs for 127+ countries'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-featured-banner')));
    await tester.pumpAndSettle();
    expect(find.text('plans-placeholder-global139'), findsOneWidget);
  });

  testWidgets('FR-R05: no featured package, no banner', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-featured-banner')), findsNothing);
  });

  testWidgets(
      'FR-R05: Chat with Support and the compatibility promo are not on '
      'Home any more (Support tab)', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Chat with Support'), findsNothing);
    expect(find.text('Check device compatibility'), findsNothing);
  });

  testWidgets('shows a retry error state when the provider throws',
      (tester) async {
    await tester
        .pumpWidget(_app(popular: AsyncError('boom', StackTrace.empty)));
    await tester.pumpAndSettle();

    expect(find.text("We couldn't load popular destinations."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('shows a loading indicator while the provider resolves',
      (tester) async {
    await tester.pumpWidget(_app(popular: const AsyncLoading()));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets(
      'FR-201b: a signed-in user with an ACTIVE eSIM sees the real usage '
      'card under the greeting', (tester) async {
    await tester.pumpWidget(_app(
      auth: const AuthAuthenticated(_token),
      esims: [_esim()],
      status: _status(),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-usage-card')), findsOneWidget);
    expect(find.text('Japan 1GB 7Days'), findsOneWidget);
  });

  testWidgets('tapping the real usage card opens that eSIM\'s detail screen',
      (tester) async {
    await tester.pumpWidget(_app(
      auth: const AuthAuthenticated(_token),
      esims: [_esim(id: 'esim-42')],
      status: _status(esimId: 'esim-42'),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-usage-card')));
    await tester.pumpAndSettle();

    expect(find.text('esim-detail-placeholder-esim-42'), findsOneWidget);
  });

  testWidgets('the usage card\'s Buy more data opens Browse', (tester) async {
    await tester.pumpWidget(_app(
      auth: const AuthAuthenticated(_token),
      esims: [_esim()],
      status: _status(),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-usage-card-buy-more')));
    await tester.pumpAndSettle();
    expect(find.text('browse-placeholder-'), findsOneWidget);
  });

  testWidgets(
      'a signed-in user with no genuinely-activated eSIM gets no usage card '
      '-- even one whose status still says RELEASED (the real, known-stale '
      'case) but was never actually activated', (tester) async {
    await tester.pumpWidget(_app(
      auth: const AuthAuthenticated(_token),
      esims: [_esim(activated: false)],
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-usage-card')), findsNothing);
    expect(find.text('Hi there 👋'), findsOneWidget);
  });

  testWidgets('auth failed at launch (offline): Home renders, never crashes',
      (tester) async {
    await tester.pumpWidget(_app(authFails: true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
