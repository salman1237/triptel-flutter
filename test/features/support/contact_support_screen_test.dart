import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/install/url_launcher_provider.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';
import 'package:triptel/features/support/application/support_providers.dart';
import 'package:triptel/features/support/data/models/support_ticket.dart';
import 'package:triptel/features/support/data/support_api.dart';
import 'package:triptel/features/support/presentation/contact_support_screen.dart';

import '../auth/secure_storage_test_mock.dart';

BootstrapData _bootstrap({
  String? whatsapp = '+8801979891996',
  String? phone = '+8801979891996',
  String? email = 'support@triptel.co',
}) =>
    BootstrapData(
      settings: PublicSettings(
        platformName: 'Triptel',
        maintenanceMode: false,
        defaultCurrency: 'EUR',
        supportWhatsapp: whatsapp,
        supportPhone: phone,
        supportEmail: email,
      ),
      rates: const [],
      languages: const [],
      fromCache: false,
    );

class _SignedOut extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthUnauthenticated();
}

class _SignedIn extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthAuthenticated(AuthToken(
        accessToken: 'jwt',
        tokenType: 'bearer',
        role: 'USER',
        userId: 'u-1',
        username: 'alice',
        mustChangePassword: false,
      ));
}

/// Signed in with no tickets yet: openSupportChat goes compose-first.
class _NoTickets implements SupportApi {
  @override
  Future<List<SupportTicket>> getTickets() async => const [];

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

Widget _app({
  BootstrapData? bootstrap,
  Object? error,
  List<Uri>? launchedInto,
  bool signedIn = false,
}) {
  final router = GoRouter(initialLocation: '/support/contact', routes: [
    GoRoute(
        path: '/support/contact',
        builder: (_, __) => const ContactSupportScreen()),
    GoRoute(
        path: '/support/chat',
        builder: (_, state) =>
            Text('chat draft=${state.uri.queryParameters['draft']}')),
    GoRoute(
        path: '/support/guest',
        builder: (_, state) =>
            Text('guest-chat draft=${state.uri.queryParameters['draft']}')),
  ]);
  return ProviderScope(
    overrides: [
      if (signedIn)
        authNotifierProvider.overrideWith(_SignedIn.new)
      else
        authNotifierProvider.overrideWith(_SignedOut.new),
      supportApiProvider.overrideWithValue(_NoTickets()),
      bootstrapProvider.overrideWith((ref) async {
        if (error != null) throw error;
        return bootstrap ?? _bootstrap();
      }),
      urlLauncherProvider.overrideWithValue((url) async {
        launchedInto?.add(url);
        return true;
      }),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(installFakeSecureStorage);

  testWidgets('shows all three real shortcuts when all are set',
      (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('contact-whatsapp-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('contact-phone-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('contact-email-row')), findsOneWidget);
    expect(find.text('+8801979891996'), findsNWidgets(2));
    expect(find.text('support@triptel.co'), findsOneWidget);
  });

  testWidgets('hides a shortcut whose field is null, keeps the rest',
      (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(bootstrap: _bootstrap(whatsapp: null)));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('contact-whatsapp-row')), findsNothing);
    expect(find.byKey(const ValueKey('contact-phone-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('contact-email-row')), findsOneWidget);
  });

  testWidgets(
      'shows a real empty state when all three fields are null, not a '
      'blank list or a crash', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(
      bootstrap: _bootstrap(whatsapp: null, phone: null, email: null),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(EmptyState), findsOneWidget);
  });

  testWidgets('tapping WhatsApp launches the real wa.me link', (tester) async {
    final launched = <Uri>[];
    _tall(tester);
    await tester.pumpWidget(_app(launchedInto: launched));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('contact-whatsapp-row')));
    await tester.pumpAndSettle();

    expect(launched, [Uri.parse('https://wa.me/8801979891996')]);
  });

  testWidgets('tapping Call us launches the real tel: link', (tester) async {
    final launched = <Uri>[];
    _tall(tester);
    await tester.pumpWidget(_app(launchedInto: launched));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('contact-phone-row')));
    await tester.pumpAndSettle();

    expect(launched, [Uri(scheme: 'tel', path: '+8801979891996')]);
  });

  testWidgets('tapping Email Support launches the real mailto: link',
      (tester) async {
    final launched = <Uri>[];
    _tall(tester);
    await tester.pumpWidget(_app(launchedInto: launched));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('contact-email-row')));
    await tester.pumpAndSettle();

    expect(launched, [Uri(scheme: 'mailto', path: 'support@triptel.co')]);
  });

  testWidgets('a load error shows a real message, not a crash', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(error: Exception('network error')));
    await tester.pumpAndSettle();

    expect(find.text("We couldn't load contact details."), findsOneWidget);
  });

  testWidgets('FR-R20: p22 layout -- both chat options, then other ways',
      (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Chat with AI Assistant'), findsOneWidget);
    expect(find.text('Instant · 24/7'), findsOneWidget);
    expect(find.text('Chat with a Support Agent'), findsOneWidget);
    expect(find.text('Human support'), findsOneWidget);
    expect(find.text('Other ways to reach us'), findsOneWidget);
  });

  testWidgets('FR-R20: the AI card opens the chat with an empty message box',
      (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('contact-ai-card')));
    await tester.pumpAndSettle();
    expect(find.text('guest-chat draft=null'), findsOneWidget);
  });

  testWidgets(
      'FR-R20: the agent card opens the chat with the request for a person '
      'ready to send', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('contact-agent-card')));
    await tester.pumpAndSettle();
    expect(find.text("guest-chat draft=I'd like to talk to a human agent."),
        findsOneWidget);
  });

  testWidgets('FR-R20: signed in, the agent card carries the draft too',
      (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(signedIn: true));
    await tester.pumpAndSettle();
    // In the app the session is always loaded; here nothing watched it yet.
    final container = ProviderScope.containerOf(
        tester.element(find.byType(ContactSupportScreen)));
    await tester.runAsync(() => container.read(authNotifierProvider.future));
    await tester.tap(find.byKey(const ValueKey('contact-agent-card')));
    await tester.pumpAndSettle();
    expect(find.text("chat draft=I'd like to talk to a human agent."),
        findsOneWidget);
  });
}
