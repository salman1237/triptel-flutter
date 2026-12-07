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

ProviderContainer _container() => ProviderContainer(
      overrides: [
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

Future<ProviderContainer> _launch(WidgetTester tester) async {
  // appRouter is a global: start every launch from a cold '/home'.
  appRouter.go('/home');
  final container = _container();
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
      container: container, child: const TriptelApp()));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets(
      'FR-R04: first launch shows the welcome; Get Started opens Home and '
      'remembers it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _launch(tester);

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome-title-0')), findsOneWidget);
    expect(find.text('Travel Anywhere.\nStay Connected.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('welcome-get-started')));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('onboarding.seen'), isTrue);
  });

  testWidgets('FR-R04: swiping moves through the 3 slides and their dots',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _launch(tester);

    double dotWidth(int i) =>
        tester.getSize(find.byKey(ValueKey('welcome-dot-$i'))).width;
    expect(dotWidth(0), greaterThan(dotWidth(1)));

    await tester.drag(
        find.byKey(const ValueKey('welcome-pages')), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Instant activation.\nGreat prices.'), findsOneWidget);
    expect(dotWidth(1), greaterThan(dotWidth(0)));

    await tester.drag(
        find.byKey(const ValueKey('welcome-pages')), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text("Need help?\nWe're here 24/7"), findsOneWidget);
  });

  testWidgets('FR-R04: a returning user goes straight to Home', (tester) async {
    SharedPreferences.setMockInitialValues({'onboarding.seen': true});
    await _launch(tester);

    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets(
      'FR-R04: a deep link still opens its screen on first launch (the '
      'welcome never blocks it)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = await _launch(tester);

    container.read(pendingTrackingTokenProvider.notifier).state = 'TOK1';
    await tester.pumpAndSettle();

    expect(find.byType(TrackingScreen), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsNothing);
  });
}
