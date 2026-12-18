import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/support/application/reply_watch.dart';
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

final _t0 = DateTime.utc(2026, 12, 18, 10);

/// FR-G04 -- the user: "Support first time chatting not responding". The
/// first message of a new chat creates the ticket; the backend's AI starts
/// answering at once, while the app is still opening the socket, so the
/// reply's broadcast can reach nobody. These tests deliver nothing over the
/// socket at all: the reply must still appear.
///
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

  /// The ticket as the server has it once the AI has answered; served
  /// from the [replyOnCall]-th `getTicket` on.
  SupportTicket? answered;
  int replyOnCall = 1 << 30;

  @override
  Future<SupportTicket> getTicket(String id) async {
    getTicketCalls++;
    if (answered != null && getTicketCalls >= replyOnCall) return answered!;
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

  int createCalls = 0;

  @override
  Future<SupportTicket> createTicket(
      {required String subject,
      required String body,
      required String category,
      List<String> filePaths = const []}) async {
    createCalls++;
    return ticket;
  }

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

SupportMessage _msg(String id, String sender, String body, int sec) =>
    SupportMessage(
      id: id,
      body: body,
      isStaff: sender != 'CUSTOMER',
      author: sender == 'AI' ? 'Triptel AI' : 'You',
      createdAt: _t0.add(Duration(seconds: sec)),
      attachments: const [],
      senderType: sender,
    );

SupportTicket _ticket(List<SupportMessage> messages) => SupportTicket(
      id: _ticketId,
      reference: 'TKT-TEST-1',
      subject: 'Hello, my data is not working',
      category: 'OTHER',
      status: 'OPEN',
      aiEnabled: true,
      messages: messages,
    );

final _question = _msg('m1', 'CUSTOMER', 'Hello, my data is not working', 0);
final _answer =
    _msg('m2', 'AI', 'Turn on data roaming for the Triptel line.', 4);

/// A fresh connection per connect (the screen may reconnect once the
/// ticket exists); [connections] keeps them, newest last.
Widget _app(_FakeSupportApi api, List<_FakeConnection> connections) =>
    ProviderScope(
      overrides: [
        supportApiProvider.overrideWithValue(api),
        supportSocketProvider(_ticketId).overrideWith((ref) {
          final socket = SupportSocket(
            ticketId: _ticketId,
            apiBaseUrl: 'https://beta.triptel.co/api/v1',
            tokenProvider: () async => 'test-token',
            connector: (_) {
              final c = _FakeConnection();
              connections.add(c);
              return c;
            },
          );
          socket.connect();
          ref.onDispose(socket.dispose);
          return socket;
        }),
      ],
      // Compose-first (FR-C905): no ticket until the first send.
      child: const MaterialApp(home: TicketThreadScreen(ticketId: null)),
    );

Future<void> _sendFirstMessage(WidgetTester tester) async {
  await tester.enterText(find.byKey(const ValueKey('ticket-reply-field')),
      'Hello, my data is not working');
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets(
      'FR-G04: the first reply appears without reopening, even when the '
      'socket never delivers it', (tester) async {
    final api = _FakeSupportApi(_ticket([_question]))
      ..answered = _ticket([_question, _answer])
      ..replyOnCall = 2; // the AI has answered by the first fallback re-read
    await tester.pumpWidget(_app(api, []));
    await tester.pumpAndSettle();

    await _sendFirstMessage(tester);
    expect(api.createCalls, 1);
    expect(find.text('Hello, my data is not working'), findsWidgets);
    // While the reply is due, the AI is shown as typing.
    expect(find.text('Triptel AI is typing'), findsOneWidget);
    expect(
        find.text('Turn on data roaming for the Triptel line.'), findsNothing);

    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    await tester.pump();
    expect(find.text('Turn on data roaming for the Triptel line.'),
        findsOneWidget);
    // Seen: the indicator goes and the re-reads stop.
    await tester.pump();
    expect(find.text('Triptel AI is typing'), findsNothing);
    final calls = api.getTicketCalls;
    await tester.pump(const Duration(seconds: 40));
    expect(api.getTicketCalls, calls);
  });

  testWidgets(
      'FR-G04: with no reply at all, the re-reads stop after 30 s and the '
      'indicator clears -- never an endless spinner', (tester) async {
    final api = _FakeSupportApi(_ticket([_question]));
    await tester.pumpWidget(_app(api, []));
    await tester.pumpAndSettle();

    await _sendFirstMessage(tester);
    final before = api.getTicketCalls;
    for (var i = 0; i < 31; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
    expect(api.getTicketCalls - before, replyRefetchSchedule.length);
    expect(find.text('Triptel AI is typing'), findsNothing);
    await tester.pump(const Duration(seconds: 60));
    expect(api.getTicketCalls - before, replyRefetchSchedule.length);
  });

  testWidgets('FR-G04: a reply that does come live ends the wait at once',
      (tester) async {
    final api = _FakeSupportApi(_ticket([_question]));
    final connections = <_FakeConnection>[];
    await tester.pumpWidget(_app(api, connections));
    await tester.pumpAndSettle();

    await _sendFirstMessage(tester);
    // One socket for the new ticket, and the screen listens to it.
    expect(connections, hasLength(1));
    connections.last.emit({
      'type': 'message',
      'message': {
        'id': 'm2',
        'body': 'Turn on data roaming for the Triptel line.',
        'is_staff': true,
        'author': 'Triptel AI',
        'sender_type': 'AI',
        'created_at': '2026-12-18T10:00:04Z',
        'attachments': [],
      },
    });
    await tester.pump();
    await tester.pump();
    expect(find.text('Turn on data roaming for the Triptel line.'),
        findsOneWidget);
    expect(find.text('Triptel AI is typing'), findsNothing);
  });

  test('FR-G04: reply detection is by id, never by clock', () {
    final known = replyIds([_question, _answer]);
    expect(known, {'m2'});
    expect(replyArrived([_question, _answer], known), isFalse);
    final later = _msg('m3', 'STAFF', 'Agent here', -999); // skewed clock
    expect(replyArrived([_question, _answer, later], known), isTrue);
    expect(replyArrived([_question, _msg('m4', 'CUSTOMER', 'again', 9)], known),
        isFalse);
  });
}
