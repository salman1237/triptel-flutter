import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/support/application/support_providers.dart';
import 'package:triptel/features/support/data/models/support_attachment.dart';
import 'package:triptel/features/support/data/models/support_category.dart';
import 'package:triptel/features/support/data/models/support_message.dart';
import 'package:triptel/features/support/data/models/support_ticket.dart';
import 'package:triptel/features/support/data/support_api.dart';
import 'package:triptel/features/support/presentation/ticket_thread_screen.dart';
import 'package:triptel/features/support_chat/application/support_chat_providers.dart';
import 'package:triptel/features/support_chat/data/support_socket.dart';

const _ticketId = 'ticket-1';

/// Same fake seam as `support_socket_test.dart` -- a hand-driven
/// connection so FR-C902's screen-level tests control exactly what the
/// "live" socket delivers, with no real network and no real
/// `flutter_secure_storage` platform channel involved.
class _FakeConnection implements SupportSocketConnection {
  final _controller = StreamController<dynamic>.broadcast();
  final List<String> sent = [];
  int? _closeCode;

  @override
  Stream<dynamic> get stream => _controller.stream;

  @override
  void add(String data) => sent.add(data);

  @override
  Future<void> close() async => _controller.close();

  @override
  int? get closeCode => _closeCode;

  void emit(Map<String, dynamic> json) => _controller.add(jsonEncode(json));

  void simulateServerClose(int? code) {
    _closeCode = code;
    _controller.close();
  }
}

class _FakeSupportApi implements SupportApi {
  _FakeSupportApi(this.ticket);
  SupportTicket ticket;
  int getTicketCalls = 0;

  @override
  Future<SupportTicket> getTicket(String id) async {
    getTicketCalls++;
    return ticket;
  }

  @override
  Future<SupportTicket> replyToTicket(String id,
          {required String body,
          List<String> filePaths = const [],
          String? sharedOrderId,
          String? sharedProductId}) =>
      throw UnimplementedError();

  @override
  Future<SupportTicket> closeTicket(String id) => throw UnimplementedError();

  @override
  Future<Uint8List> downloadAttachment(SupportAttachment attachment) =>
      throw UnimplementedError();

  @override
  Future<SupportTicket> createTicket(
          {required String subject,
          required String body,
          required String category,
          List<String> filePaths = const []}) =>
      throw UnimplementedError();

  @override
  Future<List<SupportTicket>> getTickets() => throw UnimplementedError();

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

SupportTicket _ticket({List<SupportMessage> messages = const []}) =>
    SupportTicket(
      id: _ticketId,
      reference: 'TKT-TEST-1',
      subject: 'My eSIM is not working',
      category: 'ESIM',
      status: 'ANSWERED',
      messages: messages,
    );

Widget _app(
  _FakeSupportApi api,
  SupportSocketConnector connector, {
  List<Duration>? backoffSchedule,
  String? initialDraft,
}) =>
    ProviderScope(
      overrides: [
        supportApiProvider.overrideWithValue(api),
        supportSocketProvider(_ticketId).overrideWith((ref) {
          final socket = SupportSocket(
            ticketId: _ticketId,
            apiBaseUrl: 'https://beta.triptel.co/api/v1',
            tokenProvider: () async => 'test-token',
            connector: connector,
            backoffSchedule: backoffSchedule,
          );
          socket.connect();
          ref.onDispose(socket.dispose);
          return socket;
        }),
      ],
      child: MaterialApp(
          home: TicketThreadScreen(
              ticketId: _ticketId, initialDraft: initialDraft)),
    );

void main() {
  testWidgets(
      'a message delivered live over the socket appears without a '
      'REST refetch', (tester) async {
    final api = _FakeSupportApi(_ticket());
    final connection = _FakeConnection();
    await tester.pumpWidget(_app(api, (_) => connection));
    await tester.pumpAndSettle();
    final callsBeforeLiveMessage = api.getTicketCalls;

    connection.emit({
      'type': 'message',
      'message': {
        'id': 'live-1',
        'body': 'A staff reply, delivered live.',
        'is_staff': true,
        'author': 'Support',
        'author_avatar_url': 'https://beta.triptel.co/avatar.png',
        'created_at': '2026-11-19T10:00:00Z',
        'attachments': [],
      },
    });
    await tester.pumpAndSettle();

    expect(find.text('A staff reply, delivered live.'), findsOneWidget);
    expect(api.getTicketCalls, callsBeforeLiveMessage);
  });

  testWidgets(
      'a live message is not duplicated once the REST thread '
      'catches up with the same id', (tester) async {
    final api = _FakeSupportApi(_ticket());
    final connection = _FakeConnection();
    await tester.pumpWidget(_app(api, (_) => connection));
    await tester.pumpAndSettle();

    connection.emit({
      'type': 'message',
      'message': {
        'id': 'dup-1',
        'body': 'Echoed back over the socket.',
        'is_staff': false,
        'author': 'You',
        'created_at': '2026-11-19T10:00:00Z',
        'attachments': [],
      },
    });
    await tester.pumpAndSettle();
    expect(find.text('Echoed back over the socket.'), findsOneWidget);

    // The REST list now also contains it (e.g. after the sender's own
    // POST .../messages response or a refetch) -- dedupe by id, don't
    // show it twice.
    api.ticket = _ticket(messages: [
      SupportMessage(
        id: 'dup-1',
        body: 'Echoed back over the socket.',
        isStaff: false,
        author: 'You',
        createdAt: DateTime.utc(2026, 11, 19, 10),
        attachments: const [],
      ),
    ]);
    final container = ProviderScope.containerOf(
        tester.element(find.byType(TicketThreadScreen)));
    container.invalidate(supportTicketProvider(_ticketId));
    await tester.pumpAndSettle();

    expect(find.text('Echoed back over the socket.'), findsOneWidget);
  });

  testWidgets(
      'a typing event from staff shows the indicator, which clears '
      'on its own after the documented ~3s', (tester) async {
    final api = _FakeSupportApi(_ticket());
    final connection = _FakeConnection();
    await tester.pumpWidget(_app(api, (_) => connection));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ticket-staff-typing')), findsNothing);

    connection.emit({'type': 'typing', 'from': 'staff'});
    await tester.pump(Duration.zero);
    await tester.pump();

    expect(find.byKey(const ValueKey('ticket-staff-typing')), findsOneWidget);

    // Not `pumpAndSettle` -- `_TypingDots`'s indefinitely-repeating
    // AnimationController never settles while mounted.
    await tester.pump(const Duration(seconds: 4));

    expect(find.byKey(const ValueKey('ticket-staff-typing')), findsNothing);
  });

  testWidgets(
      'a message avatar renders the real author_avatar_url when present',
      (tester) async {
    final api = _FakeSupportApi(_ticket(messages: [
      SupportMessage(
        id: 'm1',
        body: 'Hi, how can I help?',
        isStaff: true,
        author: 'Support',
        authorAvatarUrl: 'https://beta.triptel.co/staff-avatar.png',
        createdAt: DateTime.utc(2026, 11, 19),
        attachments: const [],
      ),
    ]));
    final connection = _FakeConnection();
    await tester.pumpWidget(_app(api, (_) => connection));
    await tester.pump();

    final avatar = tester.widget<KeyedSubtree>(
        find.byKey(const ValueKey('ticket-message-avatar')));
    final image = find.descendant(
      of: find.byWidget(avatar),
      matching: find.byType(CachedNetworkImage),
    );
    expect(image, findsOneWidget);
    expect(tester.widget<CachedNetworkImage>(image).imageUrl,
        'https://beta.triptel.co/staff-avatar.png');
  });

  testWidgets(
      'a reconnect (not the first connect) re-fetches the REST thread, but '
      'typing/message events alone never trigger a spurious refetch',
      (tester) async {
    final api = _FakeSupportApi(_ticket());
    final connections = <_FakeConnection>[];
    await tester.pumpWidget(_app(
      api,
      (_) {
        final c = _FakeConnection();
        connections.add(c);
        return c;
      },
      backoffSchedule: const [Duration(milliseconds: 5)],
    ));
    await tester.pumpAndSettle();
    final callsAfterFirstLoad = api.getTicketCalls;

    // A typing event alone must never trigger a refetch.
    connections.first.emit({'type': 'typing', 'from': 'staff'});
    await tester.pump();
    expect(api.getTicketCalls, callsAfterFirstLoad);

    // An ordinary disconnect (not 4401/4403) reconnects on its own and
    // fires Reconnected -- the screen must re-fetch the REST thread then,
    // since the socket is never the only source of truth (API.md section
    // 12: catches anything sent while disconnected).
    connections.first.simulateServerClose(1000);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(connections, hasLength(2));
    expect(api.getTicketCalls, callsAfterFirstLoad + 1);
  });

  testWidgets(
      'FR-R20: a prefilled draft sends no typing event; typing afterwards '
      'still does', (tester) async {
    final api = _FakeSupportApi(_ticket());
    final connection = _FakeConnection();
    await tester.pumpWidget(_app(api, (_) => connection,
        initialDraft: "I'd like to talk to a human agent."));
    await tester.pumpAndSettle();

    bool sentTyping() => connection.sent.any((f) => f.contains('typing'));
    expect(sentTyping(), isFalse);

    // Control: real typing is still reported, so the check above can fail.
    await tester.enterText(
        find.byKey(const ValueKey('ticket-reply-field')), 'Hi there');
    await tester.pumpAndSettle();
    expect(sentTyping(), isTrue);
  });

  group('FR-R21: the chat mode follows the server', () {
    SupportTicket aiTicket(bool ai) => SupportTicket(
          id: _ticketId,
          reference: 'TKT-LIVE-1',
          subject: 'Live',
          category: 'ESIM',
          status: 'OPEN',
          messages: const [],
          aiEnabled: ai,
        );

    testWidgets(
        'a live staff message means a person has the chat -- no refetch '
        'needed', (tester) async {
      final api = _FakeSupportApi(aiTicket(true));
      final connection = _FakeConnection();
      await tester.pumpWidget(_app(api, (_) => connection));
      await tester.pumpAndSettle();
      expect(find.text('AI Assistant • Online'), findsOneWidget);
      final calls = api.getTicketCalls;

      connection.emit({
        'type': 'message',
        'message': {
          'id': 'staff-1',
          'body': 'Hi, Rahim here.',
          'is_staff': true,
          'sender_type': 'STAFF',
          'author': 'Rahim',
          'created_at': '2026-12-07T10:00:00Z',
          'attachments': [],
        },
      });
      await tester.pumpAndSettle();
      expect(find.text('Human Support'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-human-banner')), findsOneWidget);
      // FR-F11: the menu stays (Contact Support), the handover item goes.
      await tester.tap(find.byKey(const ValueKey('chat-menu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-talk-to-human')), findsNothing);
      expect(api.getTicketCalls, calls);
    });

    testWidgets('a live AI message (a handoff) refetches the real mode',
        (tester) async {
      final api = _FakeSupportApi(aiTicket(true));
      final connection = _FakeConnection();
      await tester.pumpWidget(_app(api, (_) => connection));
      await tester.pumpAndSettle();
      final calls = api.getTicketCalls;

      api.ticket = aiTicket(false); // the server turned the AI off
      connection.emit({
        'type': 'message',
        'message': {
          'id': 'ai-1',
          'body': 'Thanks for reaching out - a team member will take it '
              'from here.',
          'is_staff': false,
          'sender_type': 'AI',
          'author': 'AI Assistant',
          'created_at': '2026-12-07T10:00:00Z',
          'attachments': [],
        },
      });
      await tester.pumpAndSettle();
      expect(api.getTicketCalls, calls + 1);
      expect(find.text('Human Support'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-human-banner')), findsOneWidget);
    });

    testWidgets(
        'once a refetch includes the staff message, the server value rules '
        '(a hand-back to the AI shows as AI again)', (tester) async {
      final api = _FakeSupportApi(aiTicket(true));
      final connection = _FakeConnection();
      await tester.pumpWidget(_app(api, (_) => connection));
      await tester.pumpAndSettle();
      final staff = {
        'id': 'staff-1',
        'body': 'Handing you back to the assistant.',
        'is_staff': true,
        'sender_type': 'STAFF',
        'author': 'Rahim',
        'created_at': '2026-12-07T10:00:00Z',
        'attachments': [],
      };
      connection.emit({'type': 'message', 'message': staff});
      await tester.pumpAndSettle();
      expect(find.text('Human Support'), findsOneWidget);

      // Staff handed back (FR-C511): the server says AI again, and the
      // refetched thread now contains that staff message.
      api.ticket = SupportTicket(
        id: _ticketId,
        reference: 'TKT-LIVE-1',
        subject: 'Live',
        category: 'ESIM',
        status: 'OPEN',
        messages: [SupportMessage.fromJson(staff)],
        aiEnabled: true,
      );
      connection.emit({
        'type': 'message',
        'message': {
          'id': 'ai-2',
          'body': "I'm back -- how can I help?",
          'is_staff': false,
          'sender_type': 'AI',
          'author': 'AI Assistant',
          'created_at': '2026-12-07T10:05:00Z',
          'attachments': [],
        },
      });
      await tester.pumpAndSettle();
      expect(find.text('AI Assistant • Online'), findsOneWidget);
    });
  });

  group('opens at, and follows, the newest message', () {
    List<SupportMessage> history(int n) => [
          for (var i = 0; i < n; i++)
            SupportMessage(
              id: 'h$i',
              body: 'History message $i',
              isStaff: i.isOdd,
              author: i.isOdd ? 'Support' : 'You',
              createdAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: i)),
              attachments: const [],
            ),
        ];

    testWidgets('a long thread opens on its newest message', (tester) async {
      final api = _FakeSupportApi(_ticket(messages: history(30)));
      await tester.pumpWidget(_app(api, (_) => _FakeConnection()));
      await tester.pumpAndSettle();
      expect(find.text('History message 29'), findsOneWidget);
      expect(find.text('History message 0'), findsNothing);
    });

    testWidgets('a refetch with a newer message scrolls down to it',
        (tester) async {
      final api = _FakeSupportApi(_ticket(messages: history(30)));
      final connection = _FakeConnection();
      await tester.pumpWidget(_app(api, (_) => connection));
      await tester.pumpAndSettle();

      // The staff reply lands while this screen's socket missed it (e.g.
      // the app was in the background); the AI message's refetch -- like a
      // reconnect's -- brings it in from REST.
      api.ticket = _ticket(messages: [
        ...history(30),
        SupportMessage(
          id: 'staff-new',
          body: 'A staff reply from the web admin.',
          isStaff: true,
          author: 'Support',
          createdAt: DateTime.utc(2026, 12, 2),
          attachments: const [],
        ),
      ]);
      connection.emit({
        'type': 'message',
        'message': {
          'id': 'ai-x',
          'body': 'One moment.',
          'is_staff': false,
          'sender_type': 'AI',
          'author': 'AI Assistant',
          'created_at': '2026-12-01T12:00:00Z',
          'attachments': [],
        },
      });
      await tester.pumpAndSettle();
      expect(find.text('A staff reply from the web admin.'), findsOneWidget);
    });
  });
  group('FR-F12 following new messages', () {
    // Varied bubble heights, so the lazy list's extent estimate is wrong
    // until it lays out toward the end.
    List<SupportMessage> history() => [
          for (var i = 0; i < 30; i++)
            SupportMessage(
              id: 'h-$i',
              body: i.isEven
                  ? 'Question $i'
                  : List.filled(1 + i % 5, 'A long AI answer line $i.')
                      .join(' '),
              isStaff: false,
              senderType: i.isEven ? 'CUSTOMER' : 'AI',
              author: i.isEven ? 'You' : 'AI Assistant',
              createdAt: DateTime.utc(2026, 12, 8, 9, i),
              attachments: const [],
              messageType: 'TEXT',
            ),
        ];

    ScrollPosition pos(WidgetTester tester) => tester
        .state<ScrollableState>(find.descendant(
            of: find.byKey(const ValueKey('ticket-thread-messages')),
            matching: find.byType(Scrollable)))
        .position;

    Map<String, dynamic> live(String id, String sender, String body) => {
          'type': 'message',
          'message': {
            'id': id,
            'body': body,
            'is_staff': false,
            'sender_type': sender,
            'author': sender == 'AI' ? 'AI Assistant' : 'You',
            'created_at': '2026-12-08T10:00:00Z',
            'attachments': [],
          },
        };

    testWidgets(
        'an AI reply (socket + its refetch) does not pull a reader out of '
        'history', (tester) async {
      final api = _FakeSupportApi(_ticket(messages: history()));
      final connection = _FakeConnection();
      await tester.pumpWidget(_app(api, (_) => connection));
      await tester.pumpAndSettle();
      pos(tester).jumpTo(0);
      await tester.pumpAndSettle();

      final ai = SupportMessage(
        id: 'ai-new',
        body: 'A fresh AI answer.',
        isStaff: false,
        senderType: 'AI',
        author: 'AI Assistant',
        createdAt: DateTime.utc(2026, 12, 8, 10),
        attachments: const [],
        messageType: 'TEXT',
      );
      api.ticket = _ticket(messages: [...history(), ai]);
      connection.emit(live('ai-new', 'AI', 'A fresh AI answer.'));
      await tester.pumpAndSettle();

      expect(api.getTicketCalls, greaterThan(1)); // the handoff refetch ran
      expect(pos(tester).pixels, 0);
    });

    testWidgets(
        "the customer's own message from deep history lands at the real "
        'end, in view', (tester) async {
      final api = _FakeSupportApi(_ticket(messages: history()));
      final connection = _FakeConnection();
      await tester.pumpWidget(_app(api, (_) => connection));
      await tester.pumpAndSettle();
      pos(tester).jumpTo(0);
      await tester.pumpAndSettle();

      connection.emit(live('mine-1', 'CUSTOMER', 'my new reply'));
      await tester.pumpAndSettle();

      expect(pos(tester).pixels, pos(tester).maxScrollExtent);
      expect(find.text('my new reply'), findsOneWidget);
    });
  });
}
