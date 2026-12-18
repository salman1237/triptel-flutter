import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:triptel/app/router.dart';
import 'package:triptel/core/deeplink/deep_link_providers.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/catalog/presentation/home_screen.dart';
import 'package:triptel/features/esims/data/models/esim_status.dart';
import 'package:triptel/features/auth/presentation/login_screen.dart';
import 'package:triptel/features/auth/presentation/register_screen.dart';
import 'package:triptel/features/onboarding/application/welcome_providers.dart';
import 'package:triptel/features/onboarding/presentation/welcome_screen.dart';
import 'package:triptel/features/tracking/application/tracking_providers.dart';
import 'package:triptel/features/tracking/data/tracking_api.dart';
import 'package:triptel/features/tracking/presentation/tracking_screen.dart';
import 'package:triptel/main.dart';

class _FakeTrackingApi implements TrackingApi {
  @override
  Future<EsimStatus> getPublicStatus(String token) async =>
      throw Exception('not used here');
}

ProviderContainer _container({required bool storedSession}) =>
    ProviderContainer(
      overrides: [
        storedSessionAtLaunchProvider
            .overrideWith((ref) async => storedSession),
        bootstrapProvider.overrideWith(
          (ref) async => const BootstrapData(
            settings: PublicSettings(
              platformName: 'Triptel',
              maintenanceMode: false,
              defaultCurrency: 'EUR',
            ),
            rates: [],
            languages: [],
            fromCache: false,
          ),
        ),
        popularCountriesProvider.overrideWith((ref) async => const []),
        featuredPackagesProvider.overrideWith((ref) async => const []),
        trackingApiProvider.overrideWithValue(_FakeTrackingApi()),
      ],
    );

Future<ProviderContainer> _launch(WidgetTester tester,
    {bool storedSession = false}) async {
  // appRouter is a global: start every launch from a cold '/home'.
  appRouter.go('/home');
  final container = _container(storedSession: storedSession);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
      container: container, child: const TriptelApp()));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('FR-G02: the welcome rule', () {
    // Signed out at launch, nobody signed in since, not left yet: show it.
    expect(
        shouldShowWelcome(
            storedSessionAtLaunch: false, signedInNow: false, dismissed: false),
        isTrue);
    // A stored session, a sign-in since, a dismissal, or "still loading"
    // each keep it away.
    expect(
        shouldShowWelcome(
            storedSessionAtLaunch: true, signedInNow: false, dismissed: false),
        isFalse);
    expect(
        shouldShowWelcome(
            storedSessionAtLaunch: false, signedInNow: true, dismissed: false),
        isFalse);
    expect(
        shouldShowWelcome(
            storedSessionAtLaunch: false, signedInNow: false, dismissed: true),
        isFalse);
    expect(
        shouldShowWelcome(
            storedSessionAtLaunch: null, signedInNow: false, dismissed: false),
        isFalse);
  });

  testWidgets(
      'FR-G02: signed out, every launch opens on the video welcome -- even '
      'after an earlier launch saw it', (tester) async {
    SharedPreferences.setMockInitialValues({'onboarding.seen': true});
    await _launch(tester);

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.text('Travel anywhere.\nStay connected.'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('welcome-create-account')), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome-log-in')), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome-guest')), findsOneWidget);
    // Without the plugin the clip can't play: the brand gradient stands in.
    expect(
        find.byKey(const ValueKey('welcome-video-fallback')), findsOneWidget);
  });

  testWidgets(
      'FR-G02: Continue as guest opens Home, and Home stays Home for the '
      'rest of this launch', (tester) async {
    final container = await _launch(tester);

    await tester.tap(find.byKey(const ValueKey('welcome-guest')));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(container.read(welcomeDismissedProvider), isTrue);

    appRouter.go('/home');
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('FR-G02: Create account opens Register over Home',
      (tester) async {
    await _launch(tester);
    await tester.tap(find.byKey(const ValueKey('welcome-create-account')));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsNothing);
  });

  testWidgets('FR-G02: Log in opens Sign in over Home', (tester) async {
    await _launch(tester);
    await tester.tap(find.byKey(const ValueKey('welcome-log-in')));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('FR-G02: a stored session goes straight to Home', (tester) async {
    await _launch(tester, storedSession: true);

    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets(
      'FR-G02: a deep link still opens its screen while signed out (the '
      'welcome never blocks it)', (tester) async {
    final container = await _launch(tester);

    container.read(pendingTrackingTokenProvider.notifier).state = 'TOK1';
    await tester.pumpAndSettle();

    expect(find.byType(TrackingScreen), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsNothing);
  });
}
