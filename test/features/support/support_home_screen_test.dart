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
import 'package:triptel/features/support/presentation/support_home_screen.dart';

import '../auth/secure_storage_test_mock.dart';

class _FixedAuthNotifier extends AuthNotifier {
  _FixedAuthNotifier(this._state);
  final AuthState _state;

  @override
  Future<AuthState> build() async => _state;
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

Widget _app(AuthState auth, {SupportApi? supportApi}) {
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
        path: '/support/:id',
        builder: (context, state) =>
            Text('support-thread-placeholder-${state.pathParameters['id']}'),
      ),
      GoRoute(
          path: '/compatibility/devices',
          builder: (context, state) => const Text('devices-placeholder')),
      GoRoute(
          path: '/guides/esim-setup-guide',
          builder: (context, state) => const Text('guide-placeholder')),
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
      bootstrapProvider.overrideWith((ref) async => const BootstrapData(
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

Future<void> _tapRow(WidgetTester tester, String key) async {
  final row = find.byKey(ValueKey(key));
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

void main() {
  setUp(installFakeSecureStorage);

  testWidgets('signed out: chat opens guest compose; no "My conversations"',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('support-conversations-row')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('support-chat-button')));
    await tester.pumpAndSettle();
    expect(find.text('guest-chat-placeholder'), findsOneWidget);
  });

  testWidgets('signed in: "My conversations" opens the ticket list',
      (tester) async {
    await tester.pumpWidget(_app(const AuthAuthenticated(_token)));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-conversations-row');
    expect(find.text('conversations-placeholder'), findsOneWidget);
  });

  testWidgets('device compatibility row opens FR-952', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-compatibility-row');
    expect(find.text('devices-placeholder'), findsOneWidget);
  });

  testWidgets('setup guide row opens FR-901', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-setup-guide-row');
    expect(find.text('guide-placeholder'), findsOneWidget);
  });

  testWidgets('contact row opens the FR-1104 shortcuts sheet', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-contact-row');
    expect(find.text('support@triptel.co'), findsOneWidget);
  });

  testWidgets('track: a full link and a bare token both navigate',
      (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-track-row');
    await tester.enterText(find.byKey(const ValueKey('track-esim-field')),
        'https://triptel.co/track/XYZ789');
    await tester.tap(find.byKey(const ValueKey('track-esim-submit')));
    await tester.pumpAndSettle();
    expect(find.text('track-placeholder-XYZ789'), findsOneWidget);
  });

  testWidgets('track: cancelling does not navigate', (tester) async {
    await tester.pumpWidget(_app(const AuthUnauthenticated()));
    await tester.pumpAndSettle();
    await _tapRow(tester, 'support-track-row');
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
