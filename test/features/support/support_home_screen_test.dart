import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/application/auth_state.dart';
import 'package:triptel/features/auth/data/models/auth_token.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/core/storage/secure_store.dart';
import 'package:triptel/features/support/application/support_providers.dart';
import 'package:triptel/features/support/data/models/support_attachment.dart';
import 'package:triptel/features/support/data/models/support_category.dart';
import 'package:triptel/features/support/data/models/support_ticket.dart';
import 'package:triptel/features/support/data/support_api.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/support/presentation/support_home_screen.dart';

import '../auth/secure_storage_test_mock.dart';
import 'package:triptel/core/install/url_launcher_provider.dart';

class _FixedAuthNotifier extends AuthNotifier {
  _FixedAuthNotifier(this._state);
  final AuthState? _state;

  /// Null = auth fails, like `/auth/me` with the network down at launch.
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

/// FR-C904's own fake -- not a mocktail Mock, same hand-written pattern as
/// every other `SupportApi` fake in this project's support tests.
class _FakeSupportApi implements SupportApi {
  _FakeSupportApi({
    this.tickets = const [],
    this.getTicketsError,
    this.getTicketsDelay,
  });
  List<SupportTicket> tickets;
  ApiException? getTicketsError;
  Duration? getTicketsDelay;
  SupportTicket? lastCreated;
  int createTicketCalls = 0;
  int getTicketsCalls = 0;

  @override
  Future<List<SupportTicket>> getTickets() async {
    getTicketsCalls++;
    if (getTicketsDelay != null) await Future.delayed(getTicketsDelay!);
    if (getTicketsError != null) throw getTicketsError!;
    return tickets;
  }

  @override
  Future<SupportTicket> createTicket({
    required String subject,
    required String body,
    required String category,
    List<String> filePaths = const [],
  }) async {
    final created = SupportTicket(
      id: 'new-ticket',
      reference: 'TKT-NEW',
      subject: subject,
      category: category,
      status: 'OPEN',
    );
    createTicketCalls++;
    lastCreated = created;
    return created;
  }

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

  @override
  Future<int> claimGuestTickets(String guestToken) =>
      throw UnimplementedError();
}

const _settings = PublicSettings(
  platformName: 'Triptel',
  maintenanceMode: false,
  defaultCurrency: 'EUR',
  supportWhatsapp: '+8801979891996',
  supportPhone: '+8801979891996',
  supportEmail: 'support@triptel.co',
);

Widget _app(AuthState? auth,
    {SupportApi? supportApi,
    List<Uri>? launched,
    PublicSettings settings = _settings}) {
  final router = GoRouter(
    initialLocation: '/support-home',
    routes: [
      GoRoute(
          path: '/support-home',
          builder: (context, state) => const SupportHomeScreen()),
      GoRoute(
          path: '/support',
          builder: (context, state) => const Text('conversations-placeholder')),
      GoRoute(
          path: '/support/guest',
          builder: (context, state) => const Text('guest-chat-placeholder')),
      GoRoute(
          path: '/support/chat',
          builder: (context, state) => const Text('support-chat-placeholder')),
      GoRoute(
        path: '/support/guest/:id',
        builder: (context, state) => Text(
            'support-guest-thread-placeholder-${state.pathParameters['id']}'),
      ),
      GoRoute(
          path: '/support/faq',
          builder: (context, state) => const Text('faq-placeholder')),
      GoRoute(
          path: '/support/contact',
          builder: (context, state) =>
              const Text('contact-support-placeholder')),
      GoRoute(
        path: '/support/:id',
        builder: (context, state) =>
            Text('support-thread-placeholder-${state.pathParameters['id']}'),
      ),
      GoRoute(
          path: '/compatibility',
          builder: (context, state) => const Text('compat-check-placeholder')),
      GoRoute(
          path: '/guides/install',
          builder: (context, state) => const Text('install-guide-placeholder')),
      GoRoute(
          path: '/troubleshooting',
          builder: (context, state) =>
              const Text('troubleshooting-placeholder')),
      GoRoute(
          path: '/my-esims',
          builder: (context, state) => const Text('my-esims-placeholder')),
      GoRoute(
        path: '/track/:token',
        builder: (context, state) =>
            Text('track-placeholder-${state.pathParameters['token']}'),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      authNotifierProvider.overrideWith(() => _FixedAuthNotifier(auth)),
      if (supportApi != null) supportApiProvider.overrideWithValue(supportApi),
      bootstrapProvider.overrideWith((ref) async => BootstrapData(
            settings: settings,
            rates: const [],
            languages: const [],
            fromCache: false,
          )),
      if (launched != null)
        urlLauncherProvider.overrideWithValue((uri) async {
          launched.add(uri);
          return true;
        }),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

Future<void> _tapRow(WidgetTester tester, String key) async {
  final row = find.byKey(ValueKey(key));
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

void main() {
  setUp(installFakeSecureStorage);

  testWidgets('FR-G05: WhatsApp, Call and Email buttons reach the support team',
      (tester) async {
    final launched = <Uri>[];
    await tester
        .pumpWidget(_app(const AuthUnauthenticated(), launched: launched));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('contact-buttons')), findsOneWidget);
    await _tapRow(tester, 'contact-button-whatsapp');
    await _tapRow(tester, 'contact-button-call');
    await _tapRow(tester, 'contact-button-email');
    expect(launched.map((u) => u.toString()), [
      'https://wa.me/8801979891996',
      'tel:+8801979891996',
      'mailto:support@triptel.co',
    ]);
    // They sit right under Chat with Support.
    expect(
        tester.getTopLeft(find.byKey(const ValueKey('contact-buttons'))).dy,
        greaterThan(tester
            .getBottomLeft(find.byKey(const ValueKey('support-chat-button')))
            .dy));
  });

  testWidgets('FR-G08: the Support tab has the video tutorials',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    final section = find.byKey(const ValueKey('video-tutorials'));
    await tester.ensureVisible(section);
    expect(section, findsOneWidget);
    expect(find.byKey(const ValueKey('video-tutorial-buy-install')),
        findsOneWidget);
    // The test host isn't Android: the adapter how-to stays hidden (the
    // adapter is Android-only).
    expect(find.byKey(const ValueKey('video-tutorial-adapter')), findsNothing);
  });

  testWidgets('FR-G05: screen readers can press the contact buttons',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const AuthUnauthenticated(), launched: []));
    await tester.pumpAndSettle();
    expect(
        tester.getSemantics(find.byKey(const ValueKey('contact-button-call'))),
        matchesSemantics(
            isButton: true,
            hasTapAction: true,
            label: 'Call our support team'));
    handle.dispose();
  });

  testWidgets('FR-G05: a missing contact field hides only its button',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated(),
        settings: const PublicSettings(
          platformName: 'Triptel',
          maintenanceMode: false,
          defaultCurrency: 'EUR',
          supportEmail: 'support@triptel.co',
        )));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('contact-button-email')), findsOneWidget);
    expect(find.byKey(const ValueKey('contact-button-whatsapp')), findsNothing);
    expect(find.byKey(const ValueKey('contact-button-call')), findsNothing);
  });

  testWidgets('FR-G05: no contact details at all: no empty row',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated(),
        settings: const PublicSettings(
            platformName: 'Triptel',
            maintenanceMode: false,
            defaultCurrency: 'EUR')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('contact-buttons')), findsNothing);
  });

  testWidgets('signed out: chat opens guest compose; no "My conversations"',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('support-topic-conversations')),
        findsNothing);
    await tester.tap(find.byKey(const ValueKey('support-chat-button')));
    await tester.pumpAndSettle();
    expect(find.text('guest-chat-placeholder'), findsOneWidget);
  });

  testWidgets('signed in: "My conversations" opens the ticket list',
      (tester) async {
    await tester.pumpWidget(_app(const AuthAuthenticated(_token)));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-topic-conversations');
    expect(find.text('conversations-placeholder'), findsOneWidget);
  });

  testWidgets('FR-R17: hero, search and the topic tiles in order',
      (tester) async {
    await tester.pumpWidget(_app(const AuthAuthenticated(_token)));
    await tester.pumpAndSettle();
    expect(find.text("Need help?\nWe're here 24/7"), findsOneWidget);
    expect(find.byKey(const ValueKey('support-search')), findsOneWidget);
    final labels = tester
        .widgetList<CategoryTile>(find.byType(CategoryTile))
        .map((t) => t.label)
        .toList();
    expect(labels, [
      'Install eSIM',
      'Troubleshoot',
      'FAQs',
      'Device compatibility',
      'Check data',
      'My conversations',
      'Track an eSIM',
    ]);
  });

  testWidgets('FR-R17: no tile or hero overflows on a 360 dp phone',
      (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // This phone's large system font: labels must still fit, not overflow.
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_app(const AuthAuthenticated(_token)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Stacked (icon above text) so "compatibility" / "conversations" get the
    // tile's full width: side-by-side split them mid-word on a real phone
    // at a large font (the Ahem test font can't show word breaks itself).
    final tiles = tester.widgetList<CategoryTile>(find.byType(CategoryTile));
    expect(tiles, isNotEmpty);
    expect(tiles.every((t) => t.stacked && t.subtitle != null), isTrue);
  });

  testWidgets('FR-R17: search narrows the tiles; no match says so',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    final field = find.descendant(
        of: find.byKey(const ValueKey('support-search')),
        matching: find.byType(TextField));
    await tester.enterText(field, 'roaming');
    await tester.pump();
    expect(find.byType(CategoryTile), findsOneWidget);
    expect(find.byKey(const ValueKey('support-topic-troubleshoot')),
        findsOneWidget);

    await tester.enterText(field, 'zzz');
    await tester.pump();
    expect(find.byType(CategoryTile), findsNothing);
    expect(find.byKey(const ValueKey('support-no-topics')), findsOneWidget);

    await tester.enterText(field, '');
    await tester.pump();
    expect(find.byType(CategoryTile),
        findsNWidgets(6)); // guest: 6 tiles (FR-R23 added FAQs)
  });

  testWidgets('FR-R17: Install eSIM opens the install guide', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-topic-install');
    expect(find.text('install-guide-placeholder'), findsOneWidget);
  });

  testWidgets('FR-R18: Troubleshoot opens the troubleshooting screen',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-topic-troubleshoot');
    expect(find.text('troubleshooting-placeholder'), findsOneWidget);
  });

  testWidgets('FR-R17: Device compatibility opens the real check',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-topic-compatibility');
    expect(find.text('compat-check-placeholder'), findsOneWidget);
  });

  testWidgets('FR-R17: Check data goes to My eSIMs', (tester) async {
    await tester.pumpWidget(_app(const AuthAuthenticated(_token)));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-topic-checkData');
    expect(find.text('my-esims-placeholder'), findsOneWidget);
  });

  testWidgets('FR-R17: the AI agent card opens the support chat',
      (tester) async {
    final api = _FakeSupportApi();
    await tester.pumpWidget(_app(const AuthUnauthenticated(), supportApi: api));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-ai-card');
    expect(find.text('guest-chat-placeholder'), findsOneWidget);
  });

  testWidgets(
      'auth failed at launch (network down): the tab renders as signed out, '
      'never crashes', (tester) async {
    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('support-chat-button')), findsOneWidget);
    // Signed-out view: no "My conversations" tile.
    expect(find.byKey(const ValueKey('support-topic-conversations')),
        findsNothing);
  });

  testWidgets(
      'auth failed at launch: Chat with Support retries auth, then says it '
      "couldn't reach Triptel -- never a guest chat for a stored session",
      (tester) async {
    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-chat-button')));
    await tester.pumpAndSettle();
    expect(
        find.text(
            "We couldn't reach Triptel. Check your connection and try again."),
        findsOneWidget);
    expect(find.textContaining('guest'), findsNothing);
  });

  testWidgets('FR-R23: the FAQs tile opens the FAQ screen', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-topic-faq');
    expect(find.text('faq-placeholder'), findsOneWidget);
  });

  testWidgets('FR-F11: no Contact us tile (it repeated Chat with Support)',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-topic-contact')), findsNothing);
    expect(find.text('Contact us'), findsNothing);
  });

  testWidgets('track: a full link and a bare token both navigate',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-topic-track');
    await tester.enterText(find.byKey(const ValueKey('track-esim-field')),
        'https://triptel.co/track/XYZ789');
    await tester.tap(find.byKey(const ValueKey('track-esim-submit')));
    await tester.pumpAndSettle();
    expect(find.text('track-placeholder-XYZ789'), findsOneWidget);
  });

  testWidgets('track: cancelling does not navigate', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-topic-track');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-tab')), findsOneWidget);
  });

  group('FR-C904: Chat with Support', () {
    testWidgets(
        'FR-C908: stays visible when signed out too -- guest mode replaces '
        'the old login wall', (tester) async {
      await tester.pumpWidget(_app(const AuthUnauthenticated()));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('support-chat-button')), findsOneWidget);
    });

    testWidgets('is visible when signed in', (tester) async {
      await tester.pumpWidget(_app(const AuthAuthenticated(_token)));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('support-chat-button')), findsOneWidget);
    });

    testWidgets(
        'tapping it with an existing OPEN ticket opens that ticket, no new '
        'one created', (tester) async {
      final api = _FakeSupportApi(tickets: [
        const SupportTicket(
          id: 'existing-1',
          reference: 'TKT-1',
          subject: 'Earlier question',
          category: 'OTHER',
          status: 'ANSWERED',
        ),
      ]);
      await tester
          .pumpWidget(_app(const AuthAuthenticated(_token), supportApi: api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('support-chat-button')));
      await tester.pumpAndSettle();

      expect(
          find.text('support-thread-placeholder-existing-1'), findsOneWidget);
      expect(api.lastCreated, isNull);
    });

    testWidgets(
        'tapping it with only a CLOSED ticket opens the compose-first new '
        'chat screen instead, without creating a ticket yet', (tester) async {
      final api = _FakeSupportApi(tickets: [
        const SupportTicket(
          id: 'closed-1',
          reference: 'TKT-1',
          subject: 'Old, resolved',
          category: 'OTHER',
          status: 'CLOSED',
        ),
      ]);
      await tester
          .pumpWidget(_app(const AuthAuthenticated(_token), supportApi: api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('support-chat-button')));
      await tester.pumpAndSettle();

      expect(find.text('support-chat-placeholder'), findsOneWidget);
      // FR-C905: no `body: ''` ticket creation on tap anymore -- the
      // backend 400s on that (confirmed live 2026-12-06).
      expect(api.createTicketCalls, 0);
    });

    testWidgets(
        'tapping it with no tickets at all opens the compose-first new '
        'chat screen, without creating a ticket yet', (tester) async {
      final api = _FakeSupportApi();
      await tester
          .pumpWidget(_app(const AuthAuthenticated(_token), supportApi: api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('support-chat-button')));
      await tester.pumpAndSettle();

      expect(find.text('support-chat-placeholder'), findsOneWidget);
      expect(api.createTicketCalls, 0);
    });

    testWidgets('a real server error shows the real message, never crashes',
        (tester) async {
      final api = _FakeSupportApi(
        getTicketsError:
            const ApiException(statusCode: 500, message: 'Server error.'),
      );
      await tester
          .pumpWidget(_app(const AuthAuthenticated(_token), supportApi: api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('support-chat-button')));
      await tester.pumpAndSettle();

      expect(find.text('Server error.'), findsOneWidget);
    });

    testWidgets('a rapid double-tap calls getTickets only once, not twice',
        (tester) async {
      final api = _FakeSupportApi(
        getTicketsDelay: const Duration(milliseconds: 50),
      );
      await tester
          .pumpWidget(_app(const AuthAuthenticated(_token), supportApi: api));
      await tester.pumpAndSettle();

      final button = find.byKey(const ValueKey('support-chat-button'));
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 10));
      // The button must already be disabled while the first tap's
      // getTickets() is still in flight.
      await tester.tap(button, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(api.getTicketsCalls, 1);
    });
  });

  group('FR-C908: guest (signed-out) chat', () {
    testWidgets(
        'tapping it signed out with no stored guest ticket starts a fresh '
        'guest compose -- never calls the authed getTickets', (tester) async {
      final api = _FakeSupportApi();
      await tester
          .pumpWidget(_app(const AuthUnauthenticated(), supportApi: api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('support-chat-button')));
      await tester.pumpAndSettle();

      expect(find.text('guest-chat-placeholder'), findsOneWidget);
      expect(api.getTicketsCalls, 0);
    });

    testWidgets(
        'tapping it signed out with a stored guest ticket id resumes that '
        'same guest conversation', (tester) async {
      await SecureStore().saveGuestTicketId('guest-ticket-1');
      final api = _FakeSupportApi();
      await tester
          .pumpWidget(_app(const AuthUnauthenticated(), supportApi: api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('support-chat-button')));
      await tester.pumpAndSettle();

      expect(find.text('support-guest-thread-placeholder-guest-ticket-1'),
          findsOneWidget);
      expect(api.getTicketsCalls, 0);
    });
  });
}
