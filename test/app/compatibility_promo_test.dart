import 'package:flutter/foundation.dart';
import 'package:triptel/features/catalog/presentation/home_esim_support_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:triptel/app/router.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/compatibility/application/compatibility_providers.dart';
import 'package:triptel/features/compatibility/application/esim_verdict.dart';
import 'package:triptel/features/compatibility/presentation/compatibility_intro_screen.dart';
import 'package:triptel/features/compatibility/presentation/compatibility_result_screen.dart';
import 'package:triptel/main.dart';

import '../helpers/welcome_overrides.dart';

Future<void> _pumpApp(WidgetTester tester) async {
  // `appRouter` is a module-level singleton (lib/app/router.dart), so its
  // navigation state otherwise leaks between tests in this file.
  addTearDown(() => appRouter.go('/home'));

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...skipWelcome,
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
        // Avoids the real native method channel, which has no handler in a
        // widget test and would leave CompatibilityResultScreen's loading
        // spinner animating forever (pumpAndSettle never settles).
        esimVerdictProvider.overrideWith((ref) => SynchronousFuture(
              const EsimVerdict(
                kind: EsimVerdictKind.notSupported,
                deviceLabel: 'test device',
                reason: 'This device has no eSIM hardware.',
              ),
            )),
        popularCountriesProvider.overrideWith((ref) async => const []),
        featuredPackagesProvider.overrideWith((ref) async => const []),
      ],
      child: const TriptelApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // FR-R04: these tests aren't about the first-launch welcome.
  setUp(
      () => SharedPreferences.setMockInitialValues({'onboarding.seen': true}));

  testWidgets(
      "FR-953/FR-R17: the Support tab's Device compatibility tile opens the "
      'compatibility intro, then the real check', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('Support'));
    await tester.pumpAndSettle();

    final tile = find.byKey(const ValueKey('support-topic-compatibility'));
    expect(tile, findsOneWidget);
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    // FR-R19: the tile opens the intro; "Check My Device" runs the check.
    expect(find.byType(CompatibilityIntroScreen), findsOneWidget);
    await tester.tap(find.text('Check My Device'));
    await tester.pumpAndSettle();
    expect(find.byType(CompatibilityResultScreen), findsOneWidget);
  });

  testWidgets(
      'FR-953/FR-G06: Home shows this phone\'s eSIM support (FR-G06, the '
      'user asked for it on the first page); Account has no card',
      (tester) async {
    await _pumpApp(tester);
    expect(find.byType(HomeEsimSupportCard), findsOneWidget);
    expect(find.text('Check device compatibility'), findsNothing);

    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Check device compatibility'), findsNothing);
    expect(find.text('Device compatibility'), findsNothing);
  });
}
