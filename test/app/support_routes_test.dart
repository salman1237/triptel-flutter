import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:triptel/app/router.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/esims/application/my_esims_providers.dart';

import '../features/auth/secure_storage_test_mock.dart';

/// FR-R20: the real `appRouter` wiring -- `/support/contact` resolves to
/// Contact Support (not swallowed by `/support/:id`), and `?draft=` reaches
/// the chat's message box. The screens' own tests use stub routers.
Widget _app() => ProviderScope(
      overrides: [
        bootstrapProvider.overrideWith((ref) async => const BootstrapData(
              settings: PublicSettings(
                platformName: 'Triptel',
                maintenanceMode: false,
                defaultCurrency: 'EUR',
                supportEmail: 'support@triptel.co',
              ),
              rates: [],
              languages: [],
              fromCache: false,
            )),
        myEsimsProvider.overrideWith((ref) async => const []),
        featuredPackagesProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp.router(routerConfig: appRouter),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'onboarding.seen': true});
    installFakeSecureStorage();
  });

  testWidgets('/support/contact opens Contact Support', (tester) async {
    appRouter.go('/support/contact');
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('contact-support-screen')), findsOneWidget);
  });

  testWidgets('?draft= on the compose chat fills the message box',
      (tester) async {
    appRouter.go(Uri(
            path: '/support/chat',
            queryParameters: {'draft': "I'd like to talk to a human agent."})
        .toString());
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    final field = tester
        .widget<TextField>(find.byKey(const ValueKey('ticket-reply-field')));
    expect(field.controller!.text, "I'd like to talk to a human agent.");
  });
}
