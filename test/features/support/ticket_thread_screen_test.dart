import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/core/storage/secure_store.dart';
import 'package:triptel/core/theme/tokens.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/support/application/support_attachment_opener.dart';
import 'package:triptel/features/support/application/support_image_picker.dart';
import 'package:triptel/features/support/application/support_providers.dart';
import 'package:triptel/features/support/data/models/support_attachment.dart';
import 'package:triptel/features/support/data/models/support_category.dart';
import 'package:triptel/features/support/data/models/support_message.dart';
import 'package:triptel/features/support/data/models/support_ticket.dart';
import 'package:triptel/features/support/data/support_api.dart';
import 'package:triptel/features/support/presentation/chat_v2_widgets.dart';
import 'package:triptel/features/support/presentation/ticket_thread_screen.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/features/catalog/application/catalog_providers.dart';
import 'package:triptel/features/catalog/data/catalog_api.dart';
import 'package:triptel/features/catalog/data/models/country.dart';
import 'package:triptel/features/catalog/data/models/destination.dart';
import 'package:triptel/features/catalog/data/models/featured_package.dart';
import 'package:triptel/features/catalog/data/models/product.dart';
import 'package:triptel/features/checkout/presentation/checkout_review_screen.dart';
import 'package:triptel/features/esims/application/my_esims_providers.dart';
import 'package:triptel/features/esims/data/models/my_esim.dart';
import 'package:triptel/features/support/data/models/shared_order.dart';
import 'package:triptel/features/support/data/models/shared_product.dart';

import '../auth/secure_storage_test_mock.dart';

const _ticketId = 'ticket-1';

SupportTicket _ticket({
  String status = 'ANSWERED',
  List<SupportMessage> messages = const [],
}) =>
    SupportTicket(
      id: _ticketId,
      reference: 'TKT-TEST-1',
      subject: 'My eSIM is not working',
      category: 'ESIM',
      status: status,
      messages: messages,
    );

class _FakeSupportApi implements SupportApi {
  _FakeSupportApi({
    SupportTicket? ticket,
    this.replyError,
    this.createError,
    this.guestCreateError,
    this.startGuestSessionToken = 'guest-token-1',
  }) : ticket = ticket ?? _ticket();
  SupportTicket ticket;
  final ApiException? replyError;
  final ApiException? createError;
  String? lastReplyBody;
  List<String>? lastReplyFiles;
  String? lastReplySharedOrderId;
  String? lastReplySharedProductId;
  bool closeCalled = false;

  // FR-C905: compose-first ticket creation.
  int createTicketCalls = 0;
  String? lastCreateSubject;
  String? lastCreateBody;
  List<String>? lastCreateFiles;
  SupportTicket? createdTicket;

  // FR-C908: guest (signed-out) chat.
  final ApiException? guestCreateError;
  final String startGuestSessionToken;
  int startGuestSessionCalls = 0;
  int createGuestTicketCalls = 0;
  String? lastGuestToken;
  String? lastGuestSubject;
  String? lastGuestBody;
  String? lastGuestEmail;
  SupportTicket? createdGuestTicket;
  int replyToGuestTicketCalls = 0;
  String? lastGuestReplyBody;
  String? lastGuestReplySharedProductId;
  int claimGuestTicketsCalls = 0;
  String? lastClaimedGuestToken;

  @override
  Future<SupportTicket> getTicket(String id) async =>
      (createdTicket != null && createdTicket!.id == id)
          ? createdTicket!
          : ticket;

  @override
  Future<SupportTicket> replyToTicket(
    String id, {
    required String body,
    List<String> filePaths = const [],
    String? sharedOrderId,
    String? sharedProductId,
  }) async {
    if (replyError != null) throw replyError!;
    lastReplyBody = body;
    lastReplyFiles = filePaths;
    lastReplySharedOrderId = sharedOrderId;
    lastReplySharedProductId = sharedProductId;
    ticket = SupportTicket(
      id: ticket.id,
      reference: ticket.reference,
      subject: ticket.subject,
      category: ticket.category,
      status: ticket.status,
      messages: [
        ...?ticket.messages,
        SupportMessage(
          id: 'm-new',
          body: body,
          isStaff: false,
          author: 'You',
          createdAt: DateTime.utc(2026, 11, 18),
          attachments: const [],
          messageType: sharedOrderId != null
              ? 'ORDER_SHARE'
              : sharedProductId != null
                  ? 'PRODUCT_SHARE'
                  : 'TEXT',
        ),
      ],
    );
    return ticket;
  }

  @override
  Future<SupportTicket> closeTicket(String id) async {
    closeCalled = true;
    ticket = SupportTicket(
      id: ticket.id,
      reference: ticket.reference,
      subject: ticket.subject,
      category: ticket.category,
      status: 'CLOSED',
    );
    return ticket;
  }

  @override
  Future<Uint8List> downloadAttachment(SupportAttachment attachment) =>
      throw UnimplementedError();

  @override
  Future<SupportTicket> createTicket({
    required String subject,
    required String body,
    required String category,
    List<String> filePaths = const [],
  }) async {
    createTicketCalls++;
    lastCreateSubject = subject;
    lastCreateBody = body;
    lastCreateFiles = filePaths;
    if (createError != null) throw createError!;
    createdTicket = SupportTicket(
      id: 'new-ticket-1',
      reference: 'TKT-NEW-1',
      subject: subject,
      category: category,
      status: 'OPEN',
      messages: [
        SupportMessage(
          id: 'm-first',
          body: body,
          isStaff: false,
          author: 'You',
          createdAt: DateTime.utc(2026, 12, 6),
          attachments: const [],
        ),
      ],
    );
    return createdTicket!;
  }

  @override
  Future<List<SupportTicket>> getTickets() => throw UnimplementedError();

  @override
  Future<List<SupportCategory>> getCategories() => throw UnimplementedError();

  @override
  Future<String> startGuestSession() async {
    startGuestSessionCalls++;
    return startGuestSessionToken;
  }

  @override
  Future<SupportTicket> createGuestTicket({
    required String guestToken,
    required String subject,
    required String body,
    required String category,
    String? guestEmail,
    String? sharedProductId,
    List<String> filePaths = const [],
  }) async {
    createGuestTicketCalls++;
    lastGuestToken = guestToken;
    lastGuestSubject = subject;
    lastGuestBody = body;
    lastGuestEmail = guestEmail;
    if (guestCreateError != null) throw guestCreateError!;
    createdGuestTicket = SupportTicket(
      id: 'new-guest-ticket-1',
      reference: 'TKT-GUEST-1',
      subject: subject,
      category: category,
      status: 'OPEN',
      messages: [
        SupportMessage(
          id: 'gm-first',
          body: body,
          isStaff: false,
          author: 'You',
          createdAt: DateTime.utc(2026, 12, 6),
          attachments: const [],
        ),
      ],
    );
    return createdGuestTicket!;
  }

  @override
  Future<SupportTicket> replyToGuestTicket(
    String id, {
    required String guestToken,
    required String body,
    String? sharedProductId,
    List<String> filePaths = const [],
  }) async {
    replyToGuestTicketCalls++;
    lastGuestToken = guestToken;
    lastGuestReplyBody = body;
    lastGuestReplySharedProductId = sharedProductId;
    ticket = SupportTicket(
      id: ticket.id,
      reference: ticket.reference,
      subject: ticket.subject,
      category: ticket.category,
      status: ticket.status,
      messages: [
        ...?ticket.messages,
        SupportMessage(
          id: 'gm-new',
          body: body,
          isStaff: false,
          author: 'You',
          createdAt: DateTime.utc(2026, 11, 18),
          attachments: const [],
          messageType: sharedProductId != null ? 'PRODUCT_SHARE' : 'TEXT',
        ),
      ],
    );
    return ticket;
  }

  @override
  Future<SupportTicket> getGuestTicket(String id,
          {required String guestToken}) async =>
      (createdGuestTicket != null && createdGuestTicket!.id == id)
          ? createdGuestTicket!
          : ticket;

  @override
  Future<int> claimGuestTickets(String guestToken) async {
    claimGuestTicketsCalls++;
    lastClaimedGuestToken = guestToken;
    return 1;
  }
}

/// FR-C907: a minimal fake for Buy Now's `catalogApi.getProduct(id)` call.
class _FakeCatalogApi implements CatalogApi {
  _FakeCatalogApi({this.productsById = const {}, this.getProductError});
  final Map<String, Product> productsById;
  final ApiException? getProductError;

  @override
  Future<Product> getProduct(String productId) async {
    if (getProductError != null) throw getProductError!;
    return productsById[productId]!;
  }

  @override
  Future<List<Country>> getCountries(
          {String? search, bool popularOnly = false}) =>
      throw UnimplementedError();

  @override
  Future<List<FeaturedPackage>> getFeaturedPackages() =>
      throw UnimplementedError();

  @override
  Future<List<String>> getCoverageCountries(String iso2) =>
      throw UnimplementedError();

  @override
  Future<Destination> getDestination(String slug) => throw UnimplementedError();
}

Widget _app(
  _FakeSupportApi api, {
  SupportImagePicker? picker,
  SupportAttachmentOpener? opener,
  List<MyEsim>? myEsims,
  List<FeaturedPackage>? featuredPackages,
}) {
  final router = GoRouter(
    initialLocation: '/support/$_ticketId',
    routes: [
      GoRoute(
        path: '/support/contact',
        builder: (context, state) => const Text('contact-support-placeholder'),
      ),
      GoRoute(
        path: '/support/:id',
        builder: (context, state) =>
            TicketThreadScreen(ticketId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/my-esims/:id',
        builder: (context, state) =>
            Text('esim-detail-placeholder-${state.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/explore/:slug',
        builder: (context, state) =>
            Text('plans-placeholder-${state.pathParameters['slug']}'),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      supportApiProvider.overrideWithValue(api),
      if (picker != null) supportImagePickerProvider.overrideWithValue(picker),
      if (opener != null)
        supportAttachmentOpenerProvider.overrideWithValue(opener),
      myEsimsProvider.overrideWith((ref) async => myEsims ?? const []),
      featuredPackagesProvider
          .overrideWith((ref) async => featuredPackages ?? const []),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  // FR-C902: the screen now also wires a live `SupportSocket` (reads the
  // JWT via the real `secureStoreProvider`); fake the plugin channel so
  // these REST-focused tests don't touch a real keychain/keystore. With
  // no token saved, `readToken()` resolves null and `SupportSocket`
  // no-ops rather than attempting a real network connection.
  setUp(installFakeSecureStorage);

  testWidgets('shows the real subject, reference, and status chip',
      (tester) async {
    final api = _FakeSupportApi(ticket: _ticket());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    expect(find.text('My eSIM is not working'), findsOneWidget);
    expect(find.text('TKT-TEST-1'), findsOneWidget);
    expect(find.text('Answered'), findsOneWidget);
  });

  testWidgets('shows real messages with their real author and body',
      (tester) async {
    final api = _FakeSupportApi(
      ticket: _ticket(messages: [
        SupportMessage(
          id: 'm1',
          body: 'It stopped working after I landed.',
          isStaff: false,
          author: 'You',
          createdAt: DateTime.utc(2026, 11, 10),
          attachments: const [],
        ),
        SupportMessage(
          id: 'm2',
          body: 'Can you share the error you see?',
          isStaff: true,
          author: 'Support',
          createdAt: DateTime.utc(2026, 11, 11),
          attachments: const [],
        ),
      ]),
    );
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    expect(find.text('It stopped working after I landed.'), findsOneWidget);
    expect(find.text('Can you share the error you see?'), findsOneWidget);
    // FR-R21 (p23): the customer's own bubbles carry no name; support's do.
    expect(find.text('You'), findsNothing);
    expect(find.text('Support'), findsOneWidget);
    final mine = tester.widget<Container>(
        find.byKey(const ValueKey('ticket-message-bubble-m1')));
    expect((mine.decoration! as BoxDecoration).color, AppColors.primary);
    final theirs = tester.widget<Container>(
        find.byKey(const ValueKey('ticket-message-bubble-m2')));
    expect((theirs.decoration! as BoxDecoration).color, AppColors.surface);
    // The time sits inside each bubble.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('ticket-message-bubble-m1')),
            matching: find.byKey(const ValueKey('ticket-message-time-m1'))),
        findsOneWidget);
  });

  testWidgets('a RESOLVED ticket shows the resolved banner', (tester) async {
    final api = _FakeSupportApi(ticket: _ticket(status: 'RESOLVED'));
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('ticket-resolved-banner')), findsOneWidget);
  });

  testWidgets(
      'a CLOSED ticket hides the reply field and shows the closed notice',
      (tester) async {
    final api = _FakeSupportApi(ticket: _ticket(status: 'CLOSED'));
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ticket-reply-field')), findsNothing);
    expect(find.byKey(const ValueKey('ticket-close-button')), findsNothing);
    expect(find.byKey(const ValueKey('ticket-closed-notice')), findsOneWidget);
  });

  testWidgets('sending a real reply calls the real API and clears the field',
      (tester) async {
    final api = _FakeSupportApi(ticket: _ticket());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('ticket-reply-field')), 'Still broken.');
    await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
    await tester.pumpAndSettle();

    expect(api.lastReplyBody, 'Still broken.');
    expect(find.text('Still broken.'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Still broken.'), findsNothing);
  });

  testWidgets('sending an empty reply shows a real client-side error',
      (tester) async {
    final api = _FakeSupportApi(ticket: _ticket());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
    await tester.pumpAndSettle();

    expect(find.text('Write a reply first.'), findsOneWidget);
    expect(api.lastReplyBody, isNull);
  });

  testWidgets(
      'a real server error on reply (e.g. the documented 400 for a '
      'just-closed ticket) shows the real message', (tester) async {
    final api = _FakeSupportApi(
      ticket: _ticket(),
      replyError: const ApiException(
          statusCode: 400, message: 'This ticket is closed.'),
    );
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('ticket-reply-field')), 'Hello?');
    await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
    await tester.pumpAndSettle();

    expect(find.text('This ticket is closed.'), findsOneWidget);
  });

  testWidgets('tapping Close ticket calls the real close API', (tester) async {
    final api = _FakeSupportApi(ticket: _ticket());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('ticket-close-button')));
    await tester.pumpAndSettle();

    expect(api.closeCalled, isTrue);
    expect(find.text('Closed'), findsOneWidget);
  });

  testWidgets(
      'adding a real photo attachment then sending includes its real path',
      (tester) async {
    final api = _FakeSupportApi(ticket: _ticket());
    await tester
        .pumpWidget(_app(api, picker: () async => '/tmp/reply-photo.jpg'));
    await tester.pumpAndSettle();

    await tester
        .tap(find.byKey(const ValueKey('ticket-reply-add-attachment-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('ticket-reply-field')), 'See attached.');
    await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
    await tester.pumpAndSettle();

    expect(api.lastReplyFiles, ['/tmp/reply-photo.jpg']);
  });

  testWidgets('removing a reply attachment drops its real path',
      (tester) async {
    final api = _FakeSupportApi(ticket: _ticket());
    await tester
        .pumpWidget(_app(api, picker: () async => '/tmp/reply-photo.jpg'));
    await tester.pumpAndSettle();

    await tester
        .tap(find.byKey(const ValueKey('ticket-reply-add-attachment-button')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('ticket-reply-remove-attachment-0')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('ticket-reply-field')), 'No file.');
    await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
    await tester.pumpAndSettle();

    expect(api.lastReplyFiles, isEmpty);
  });

  testWidgets('tapping a real attachment calls the real authenticated opener',
      (tester) async {
    SupportAttachment? opened;
    final api = _FakeSupportApi(
      ticket: _ticket(messages: [
        SupportMessage(
          id: 'm1',
          body: 'See photo.',
          isStaff: true,
          author: 'Support',
          createdAt: DateTime.utc(2026, 11, 11),
          attachments: const [
            SupportAttachment(
              id: 'att-1',
              name: 'screenshot.png',
              contentType: 'image/png',
              sizeBytes: 100,
              url: '/api/v1/support/attachments/att-1',
            ),
          ],
        ),
      ]),
    );
    await tester.pumpWidget(
        _app(api, opener: (attachment) async => opened = attachment));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('ticket-attachment-att-1')));
    await tester.pumpAndSettle();

    expect(opened?.id, 'att-1');
  });

  testWidgets('a load error shows ErrorState with a working retry',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        supportTicketProvider(_ticketId)
            .overrideWith((ref) async => throw Exception('network error')),
      ],
      child: const MaterialApp(home: TicketThreadScreen(ticketId: _ticketId)),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(ErrorState), findsOneWidget);
  });

  group('FR-C903: share an order or package', () {
    final esim = MyEsim(
      id: 'esim-1',
      orderId: 'order-1',
      orderNo: 'ORD-1',
      productTitle: 'Bangladesh 1GB 7Days',
      dataAmountGb: 1,
      isUnlimited: false,
      validityDays: 7,
      iccid: '',
      lpaString: '',
      qrCodeData: '',
      smdpAddress: '',
      status: 'ACTIVE',
      isMockFallback: false,
      createdAt: DateTime.utc(2026, 11, 1),
      activatedAt: null,
      expiresAt: null,
      isBeneficiary: false,
    );
    final package = FeaturedPackage(
      productId: 'product-1',
      title: 'Japan 3GB 15Days',
      retailPrice: Money.parseEur('18.99'),
      dataAmountGb: 3,
      validityDays: 15,
      isUnlimited: false,
      countryCount: 1,
      countryIso2: 'JP',
      countryName: 'Japan',
      countrySlug: 'japan',
      flagUrl: null,
    );

    testWidgets(
        'tapping the share button opens the picker with My orders and '
        'Packages tabs', (tester) async {
      final api = _FakeSupportApi(ticket: _ticket());
      await tester.pumpWidget(_app(api, myEsims: [esim]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ticket-reply-share-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('share-picker-tabs')), findsOneWidget);
      expect(find.byKey(ValueKey('share-order-${esim.id}')), findsOneWidget);
    });

    testWidgets(
        'picking an order shows the pending-share chip, and sending '
        'includes the real shared_order_id', (tester) async {
      final api = _FakeSupportApi(ticket: _ticket());
      await tester.pumpWidget(_app(api, myEsims: [esim]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ticket-reply-share-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('share-order-${esim.id}')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('ticket-pending-share-label')),
          findsOneWidget);
      expect(find.textContaining('Bangladesh 1GB 7Days'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(api.lastReplySharedOrderId, 'order-1');
      expect(api.lastReplySharedProductId, isNull);
      // The chip clears after a successful send.
      expect(find.byKey(const ValueKey('ticket-pending-share-label')),
          findsNothing);
    });

    testWidgets(
        'picking a package shows the pending-share chip, and sending '
        'includes the real shared_product_id', (tester) async {
      final api = _FakeSupportApi(ticket: _ticket());
      await tester.pumpWidget(_app(api, featuredPackages: [package]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ticket-reply-share-button')));
      await tester.pumpAndSettle();
      // Switch to the "Packages" tab of the segmented pill.
      await tester.tap(find.text('Packages'));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(ValueKey('share-product-${package.productId}')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('ticket-pending-share-label')),
          findsOneWidget);
      expect(find.textContaining('Japan 3GB 15Days'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(api.lastReplySharedProductId, 'product-1');
      expect(api.lastReplySharedOrderId, isNull);
    });

    testWidgets('the X button clears a pending share before sending',
        (tester) async {
      final api = _FakeSupportApi(ticket: _ticket());
      await tester.pumpWidget(_app(api, myEsims: [esim]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ticket-reply-share-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('share-order-${esim.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ticket-pending-share-label')),
          findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('ticket-reply-remove-share')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('ticket-pending-share-label')),
          findsNothing);
    });

    testWidgets(
        'a share-only reply (no text) is allowed to send, not blocked by '
        'the "write a reply first" client-side check', (tester) async {
      final api = _FakeSupportApi(ticket: _ticket());
      await tester.pumpWidget(_app(api, myEsims: [esim]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ticket-reply-share-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('share-order-${esim.id}')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(find.text('Write a reply first.'), findsNothing);
      expect(api.lastReplySharedOrderId, 'order-1');
    });

    testWidgets('an ORDER_SHARE message renders a rich order card',
        (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: '',
            isStaff: false,
            author: 'You',
            createdAt: DateTime.utc(2026, 11, 19),
            attachments: const [],
            messageType: 'ORDER_SHARE',
            sharedOrder: const SharedOrder(
              id: 'order-1',
              orderNo: 'ORD-1',
              status: 'COMPLETED',
              totalAmount: Money(1250),
              productTitle: 'Bangladesh 1GB 7Days',
              esimProfileId: 'esim-1',
            ),
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      expect(
          find.byKey(const ValueKey('ticket-shared-order-m1')), findsOneWidget);
      expect(find.textContaining('Bangladesh 1GB 7Days'), findsOneWidget);
      expect(find.textContaining('ORD-1'), findsOneWidget);
    });

    testWidgets('a PRODUCT_SHARE message renders a rich product card',
        (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: 'Check this one',
            isStaff: true,
            author: 'Support',
            createdAt: DateTime.utc(2026, 11, 19),
            attachments: const [],
            messageType: 'PRODUCT_SHARE',
            sharedProduct: const SharedProduct(
              id: 'product-1',
              title: 'Japan 3GB 15Days',
              dataAmountGb: 3,
              validityDays: 15,
              isUnlimited: false,
              retailPrice: Money(1899),
              countrySlug: 'japan',
            ),
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('ticket-shared-product-m1')),
          findsOneWidget);
      expect(find.textContaining('Japan 3GB 15Days'), findsOneWidget);
      expect(find.text('Check this one'), findsOneWidget);
    });

    testWidgets(
        'an ORDER_SHARE message with a deleted shared order shows a '
        'readable placeholder, not a crash', (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: '',
            isStaff: false,
            author: 'You',
            createdAt: DateTime.utc(2026, 11, 19),
            attachments: const [],
            messageType: 'ORDER_SHARE',
            sharedOrder: null,
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      expect(find.text('This shared order is no longer available.'),
          findsOneWidget);
    });

    testWidgets(
        'tapping an ORDER_SHARE card with a provisioned eSIM opens its '
        'detail screen', (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: '',
            isStaff: false,
            author: 'You',
            createdAt: DateTime.utc(2026, 11, 19),
            attachments: const [],
            messageType: 'ORDER_SHARE',
            sharedOrder: const SharedOrder(
              id: 'order-1',
              orderNo: 'ORD-1',
              status: 'COMPLETED',
              totalAmount: Money(1250),
              productTitle: 'Bangladesh 1GB 7Days',
              esimProfileId: 'esim-1',
            ),
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ticket-shared-order-tap')));
      await tester.pumpAndSettle();

      expect(find.text('esim-detail-placeholder-esim-1'), findsOneWidget);
    });

    testWidgets(
        "tapping an ORDER_SHARE card for an order that hasn't provisioned "
        'an eSIM yet does nothing (no esim_profile_id to open)',
        (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: '',
            isStaff: false,
            author: 'You',
            createdAt: DateTime.utc(2026, 11, 19),
            attachments: const [],
            messageType: 'ORDER_SHARE',
            sharedOrder: const SharedOrder(
              id: 'order-1',
              orderNo: 'ORD-1',
              status: 'PENDING',
              totalAmount: Money(1250),
              productTitle: 'Bangladesh 1GB 7Days',
              esimProfileId: null,
            ),
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ticket-shared-order-tap')),
          warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byType(TicketThreadScreen), findsOneWidget);
    });

    testWidgets(
        "tapping a PRODUCT_SHARE card opens that country's plans screen",
        (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: 'Check this one',
            isStaff: true,
            author: 'Support',
            createdAt: DateTime.utc(2026, 11, 19),
            attachments: const [],
            messageType: 'PRODUCT_SHARE',
            sharedProduct: const SharedProduct(
              id: 'product-1',
              title: 'Japan 3GB 15Days',
              dataAmountGb: 3,
              validityDays: 15,
              isUnlimited: false,
              retailPrice: Money(1899),
              countrySlug: 'japan',
            ),
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      // FR-C907 added a Buy Now button inside the same card -- tap the
      // title text (part of the card's own tap target, outside the
      // button's smaller one) rather than the card's geometric centre,
      // which now falls on the button instead.
      await tester.tap(find.text('Japan 3GB 15Days'));
      await tester.pumpAndSettle();

      expect(find.text('plans-placeholder-japan'), findsOneWidget);
    });
  });

  group('FR-C906: AI assistant messages', () {
    testWidgets(
        'an AI message shows an AI badge and renders on the support side',
        (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: 'I can help with that.',
            isStaff: false,
            senderType: 'AI',
            author: 'AI Assistant',
            createdAt: DateTime.utc(2026, 12, 6),
            attachments: const [],
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      expect(find.text('AI Assistant'), findsOneWidget);
      expect(find.text('I can help with that.'), findsOneWidget);
      expect(find.byKey(const ValueKey('ticket-message-ai-badge')),
          findsOneWidget);
      // Support-side alignment: the message column starts at the leading
      // edge, same as a staff reply -- not the trailing edge a CUSTOMER
      // message (is_staff: false too) would use.
      final column = tester.widget<Column>(find
          .descendant(
            of: find.byKey(const ValueKey('ticket-message-m1')),
            matching: find.byType(Column),
          )
          .first); // the message's own column, not its bubble's
      expect(column.crossAxisAlignment, CrossAxisAlignment.start);
    });

    testWidgets(
        'an AI message bubble is never the same colour as a staff bubble',
        (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm-staff',
            body: 'From a real agent.',
            isStaff: true,
            author: 'Support',
            createdAt: DateTime.utc(2026, 12, 6, 9),
            attachments: const [],
          ),
          SupportMessage(
            id: 'm-ai',
            body: 'From the assistant.',
            isStaff: false,
            senderType: 'AI',
            author: 'AI Assistant',
            createdAt: DateTime.utc(2026, 12, 6, 9, 1),
            attachments: const [],
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      Color bubbleColor(String text) => (tester
              .widget<Container>(find
                  .ancestor(
                    of: find.text(text),
                    matching: find.byType(Container),
                  )
                  .first)
              .decoration as BoxDecoration)
          .color!;

      final staffColor = bubbleColor('From a real agent.');
      final aiColor = bubbleColor('From the assistant.');
      expect(aiColor, isNot(staffColor));
      expect(aiColor, AppColors.aiBubble);
      expect(staffColor, AppColors.surface);
    });

    testWidgets(
        'a card-only AI message hides the literal "(attachment only)" body',
        (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: '(attachment only)',
            isStaff: false,
            senderType: 'AI',
            author: 'AI Assistant',
            messageType: 'PRODUCT_SHARE',
            sharedProduct: const SharedProduct(
              id: 'product-1',
              title: 'Japan 3GB 15Days',
              dataAmountGb: 3,
              validityDays: 15,
              isUnlimited: false,
              retailPrice: Money(1899),
              countrySlug: 'japan',
            ),
            createdAt: DateTime.utc(2026, 12, 6),
            attachments: const [],
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      expect(find.text('(attachment only)'), findsNothing);
      expect(find.text('Japan 3GB 15Days'), findsOneWidget);
    });

    testWidgets(
        'a plain message with no sender_type (pre-AI-feature data) still '
        'renders as a normal customer message', (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: 'hello',
            isStaff: false,
            author: 'You',
            createdAt: DateTime.utc(2026, 11, 1),
            attachments: const [],
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      expect(
          find.byKey(const ValueKey('ticket-message-ai-badge')), findsNothing);
      final column = tester.widget<Column>(find
          .descendant(
            of: find.byKey(const ValueKey('ticket-message-m1')),
            matching: find.byType(Column),
          )
          .first); // the message's own column, not its bubble's
      expect(column.crossAxisAlignment, CrossAxisAlignment.end);
    });
  });

  group('FR-C907: package lists + Buy Now from chat', () {
    SharedProduct product(String id, String title) => SharedProduct(
          id: id,
          title: title,
          dataAmountGb: 3,
          validityDays: 15,
          isUnlimited: false,
          retailPrice: Money(1899),
          countrySlug: 'japan',
          countryName: 'Japan',
        );

    testWidgets(
        'a PRODUCT_LIST message renders its body then a card per product',
        (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: "Here's what I found:",
            isStaff: false,
            senderType: 'AI',
            author: 'AI Assistant',
            messageType: 'PRODUCT_LIST',
            createdAt: DateTime.utc(2026, 12, 6),
            attachments: const [],
            sharedProducts: [
              product('p1', 'Japan 3GB 15Days'),
              product('p2', 'Japan 5GB 30Days'),
            ],
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      expect(find.text("Here's what I found:"), findsOneWidget);
      expect(find.text('Japan 3GB 15Days'), findsOneWidget);
      expect(find.text('Japan 5GB 30Days'), findsOneWidget);
      expect(find.byKey(const ValueKey('ticket-product-list-toggle')),
          findsNothing);
      // FR-R21 (p27): each card has a filled Buy Now, and no "Recommended"
      // badge -- the API doesn't mark one.
      expect(find.text('Buy Now'), findsNWidgets(2));
      expect(find.textContaining('Recommended'), findsNothing);
    });

    testWidgets(
        'more than 5 products fold behind "Show all N", which expands and '
        'collapses', (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: '',
            isStaff: false,
            senderType: 'AI',
            author: 'AI Assistant',
            messageType: 'PRODUCT_LIST',
            createdAt: DateTime.utc(2026, 12, 6),
            attachments: const [],
            sharedProducts: [
              for (var i = 1; i <= 7; i++) product('p$i', 'Package $i'),
            ],
          ),
        ]),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      for (var i = 1; i <= 5; i++) {
        expect(find.text('Package $i'), findsOneWidget);
      }
      expect(find.text('Package 6'), findsNothing);
      expect(find.text('Package 7'), findsNothing);
      expect(find.text('Show all 7'), findsOneWidget);

      final toggle = find.byKey(const ValueKey('ticket-product-list-toggle'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      for (var i = 1; i <= 7; i++) {
        expect(find.text('Package $i'), findsOneWidget);
      }
      expect(find.text('Show fewer'), findsOneWidget);

      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(find.text('Package 6'), findsNothing);
      expect(find.text('Show all 7'), findsOneWidget);
    });

    testWidgets(
        'Buy now on a PRODUCT_SHARE card fetches the real product and goes '
        'to checkout review', (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: 'Check this one',
            isStaff: true,
            author: 'Support',
            createdAt: DateTime.utc(2026, 11, 19),
            attachments: const [],
            messageType: 'PRODUCT_SHARE',
            sharedProduct: product('product-1', 'Japan 3GB 15Days'),
          ),
        ]),
      );
      final router = GoRouter(
        initialLocation: '/support/$_ticketId',
        routes: [
          GoRoute(
            path: '/support/:id',
            builder: (context, state) =>
                TicketThreadScreen(ticketId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/checkout/review',
            builder: (context, state) {
              final args = state.extra as CheckoutReviewArgs;
              return Text(
                  'checkout-placeholder-${args.product.id}-${args.countryName}');
            },
          ),
        ],
      );
      final fetchedProduct = Product(
        id: 'product-1',
        countryId: 1,
        titleEn: 'Japan 3GB 15Days',
        dataAmountGb: 3,
        validityDays: 15,
        retailPrice: Money(1899),
        isUnlimited: false,
        isActive: true,
        isFeatured: false,
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          supportApiProvider.overrideWithValue(api),
          catalogApiProvider.overrideWithValue(
              _FakeCatalogApi(productsById: {'product-1': fetchedProduct})),
          myEsimsProvider.overrideWith((ref) async => const []),
          featuredPackagesProvider.overrideWith((ref) async => const []),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey('ticket-product-buy-now-product-1')));
      await tester.pumpAndSettle();

      expect(find.text('checkout-placeholder-product-1-Japan'), findsOneWidget);
    });

    testWidgets(
        'a Buy now server error shows the real message, stays on the thread',
        (tester) async {
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: 'Check this one',
            isStaff: true,
            author: 'Support',
            createdAt: DateTime.utc(2026, 11, 19),
            attachments: const [],
            messageType: 'PRODUCT_SHARE',
            sharedProduct: product('product-1', 'Japan 3GB 15Days'),
          ),
        ]),
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          supportApiProvider.overrideWithValue(api),
          catalogApiProvider.overrideWithValue(_FakeCatalogApi(
              getProductError: ApiException(
                  message: 'That package is no longer available.'))),
          myEsimsProvider.overrideWith((ref) async => const []),
          featuredPackagesProvider.overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(home: TicketThreadScreen(ticketId: _ticketId)),
      ));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey('ticket-product-buy-now-product-1')));
      await tester.pumpAndSettle();

      expect(find.text('That package is no longer available.'), findsOneWidget);
      expect(find.byType(TicketThreadScreen), findsOneWidget);
    });
  });

  group('FR-C908: guest (signed-out) chat', () {
    Widget guestApp(_FakeSupportApi api, {String? ticketId}) => ProviderScope(
          overrides: [
            supportApiProvider.overrideWithValue(api),
            myEsimsProvider.overrideWith((ref) async => const []),
            featuredPackagesProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            home: TicketThreadScreen(ticketId: ticketId, isGuest: true),
          ),
        );

    testWidgets('compose mode shows an email (optional) field', (tester) async {
      await tester.pumpWidget(guestApp(_FakeSupportApi()));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('ticket-guest-email-field')),
          findsOneWidget);
    });

    testWidgets(
        'a guest with no stored token mints one, then creates the real '
        'guest ticket and continues as its live thread', (tester) async {
      final api = _FakeSupportApi();
      await tester.pumpWidget(guestApp(api));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const ValueKey('ticket-reply-field')), 'Hi, I need help');
      await tester.enterText(
          find.byKey(const ValueKey('ticket-guest-email-field')),
          'guest@example.com');
      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(api.startGuestSessionCalls, 1);
      expect(api.createGuestTicketCalls, 1);
      expect(api.lastGuestToken, 'guest-token-1');
      expect(api.lastGuestBody, 'Hi, I need help');
      expect(api.lastGuestEmail, 'guest@example.com');
      // Continues as the live thread for the new guest ticket -- no more
      // compose placeholder (subject == body here, so the text shows
      // twice: the thread title and the message bubble), no Close button
      // (no guest close endpoint).
      expect(find.byKey(const ValueKey('new-chat-placeholder')), findsNothing);
      expect(find.text('Hi, I need help'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('ticket-close-button')), findsNothing);
    });

    testWidgets(
        'a guest with an already-stored token reuses it, never '
        'mints a second one', (tester) async {
      await SecureStore().saveGuestToken('existing-guest-token');
      final api = _FakeSupportApi();
      await tester.pumpWidget(guestApp(api));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const ValueKey('ticket-reply-field')), 'Still need help');
      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(api.startGuestSessionCalls, 0);
      expect(api.lastGuestToken, 'existing-guest-token');
    });

    testWidgets(
        'resuming an existing guest ticket loads it via the guest '
        'endpoint, with no Close button', (tester) async {
      await SecureStore().saveGuestToken('existing-guest-token');
      final api = _FakeSupportApi(
        ticket: _ticket(messages: [
          SupportMessage(
            id: 'm1',
            body: 'Earlier guest message',
            isStaff: false,
            author: 'You',
            createdAt: DateTime.utc(2026, 12, 6),
            attachments: const [],
          ),
        ]),
      );
      await tester.pumpWidget(guestApp(api, ticketId: _ticketId));
      await tester.pumpAndSettle();

      expect(find.text('Earlier guest message'), findsOneWidget);
      expect(find.byKey(const ValueKey('ticket-close-button')), findsNothing);
    });

    testWidgets(
        'replying on an existing guest ticket calls the guest '
        'reply endpoint, never the authed one', (tester) async {
      await SecureStore().saveGuestToken('existing-guest-token');
      final api = _FakeSupportApi(ticket: _ticket());
      await tester.pumpWidget(guestApp(api, ticketId: _ticketId));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const ValueKey('ticket-reply-field')), 'A follow-up');
      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(api.replyToGuestTicketCalls, 1);
      expect(api.lastGuestReplyBody, 'A follow-up');
      expect(api.lastReplyBody, isNull); // the authed replyToTicket, unused
    });

    testWidgets(
        'the share picker hides the "My orders" tab -- a guest can share a '
        'package but never an order', (tester) async {
      await SecureStore().saveGuestToken('existing-guest-token');
      final api = _FakeSupportApi(ticket: _ticket());
      await tester.pumpWidget(guestApp(api, ticketId: _ticketId));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ticket-reply-share-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('share-picker-tabs')), findsNothing);
      expect(find.text('No packages available.'), findsOneWidget);
    });

    testWidgets(
        'a real server error on guest ticket creation shows the real '
        'message and stays in compose mode, not crashed', (tester) async {
      final api = _FakeSupportApi(
        startGuestSessionToken: 'fresh-guest-token',
        guestCreateError: const ApiException(
            statusCode: 400, message: 'Write a message or attach a file.'),
      );
      await tester.pumpWidget(guestApp(api));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const ValueKey('ticket-reply-field')), 'Hello');
      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(find.text('Write a message or attach a file.'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('new-chat-placeholder')), findsOneWidget);
      // The session token is still minted (and would be reused on retry)
      // even though ticket creation itself failed.
      expect(api.lastGuestToken, 'fresh-guest-token');
    });
  });

  group('FR-C905: compose-first new chat (no ticket yet)', () {
    Widget composeApp(_FakeSupportApi api) => ProviderScope(
          overrides: [supportApiProvider.overrideWithValue(api)],
          child: const MaterialApp(home: TicketThreadScreen()),
        );

    testWidgets('shows a compose prompt, no messages, no ticket chrome',
        (tester) async {
      final api = _FakeSupportApi();
      await tester.pumpWidget(composeApp(api));
      await tester.pumpAndSettle();

      expect(
          find.byKey(const ValueKey('new-chat-placeholder')), findsOneWidget);
      expect(find.byKey(const ValueKey('ticket-reply-field')), findsOneWidget);
      expect(find.byKey(const ValueKey('ticket-close-button')), findsNothing);
      expect(api.createTicketCalls, 0);
    });

    testWidgets(
        'sending with no text and no attachment shows a client error, '
        'never calls createTicket', (tester) async {
      final api = _FakeSupportApi();
      await tester.pumpWidget(composeApp(api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(find.text('Write a message first.'), findsOneWidget);
      expect(api.createTicketCalls, 0);
    });

    testWidgets(
        'sending a real first message creates the ticket (never an empty '
        'body) and the screen continues as that ticket\'s live thread',
        (tester) async {
      final api = _FakeSupportApi();
      await tester.pumpWidget(composeApp(api));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('ticket-reply-field')),
          'My eSIM stopped working after I landed.');
      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(api.createTicketCalls, 1);
      expect(api.lastCreateBody, 'My eSIM stopped working after I landed.');
      expect(api.lastCreateSubject, 'My eSIM stopped working after I landed.');
      // Continues as the real thread for the new id -- the compose
      // placeholder is gone, the first message now shows as a real
      // message bubble (and, since subject == body here, also as the
      // thread's title), and ticket chrome (Close button) is back.
      expect(find.byKey(const ValueKey('new-chat-placeholder')), findsNothing);
      expect(find.text('My eSIM stopped working after I landed.'),
          findsNWidgets(2));
      expect(find.byKey(const ValueKey('ticket-close-button')), findsOneWidget);
    });

    testWidgets(
        'a short first line falls back to the generic "Chat with Support" '
        'subject', (tester) async {
      final api = _FakeSupportApi();
      await tester.pumpWidget(composeApp(api));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const ValueKey('ticket-reply-field')), 'hi');
      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(api.lastCreateSubject, 'Chat with Support');
      expect(api.lastCreateBody, 'hi');
    });

    testWidgets('a long first line is cut to 60 characters for the subject',
        (tester) async {
      final api = _FakeSupportApi();
      await tester.pumpWidget(composeApp(api));
      await tester.pumpAndSettle();

      final longLine = 'A' * 90;
      await tester.enterText(
          find.byKey(const ValueKey('ticket-reply-field')), longLine);
      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(api.lastCreateSubject, 'A' * 60);
      expect(api.lastCreateBody, longLine);
    });

    testWidgets(
        'a real server error on creation shows the real message and '
        'stays in compose mode, not crashed', (tester) async {
      final api = _FakeSupportApi(
        createError: const ApiException(
            statusCode: 400, message: 'Write a message or attach a file.'),
      );
      await tester.pumpWidget(composeApp(api));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const ValueKey('ticket-reply-field')), 'Hello');
      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(find.text('Write a message or attach a file.'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('new-chat-placeholder')), findsOneWidget);
    });

    testWidgets(
        'an attachment-only first message (no text) is allowed to '
        'send', (tester) async {
      final api = _FakeSupportApi();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          supportApiProvider.overrideWithValue(api),
          supportImagePickerProvider
              .overrideWithValue(() async => '/tmp/first-photo.jpg'),
        ],
        child: const MaterialApp(home: TicketThreadScreen()),
      ));
      await tester.pumpAndSettle();

      await tester.tap(
          find.byKey(const ValueKey('ticket-reply-add-attachment-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ticket-reply-send-button')));
      await tester.pumpAndSettle();

      expect(api.createTicketCalls, 1);
      expect(api.lastCreateBody, '');
      expect(api.lastCreateFiles, ['/tmp/first-photo.jpg']);
      expect(api.lastCreateSubject, 'Chat with Support');
    });
  });

  group('FR-R20: initialDraft', () {
    testWidgets("prefills an existing thread's message box, unsent",
        (tester) async {
      final api = _FakeSupportApi(ticket: _ticket());
      await tester.pumpWidget(ProviderScope(
        overrides: [
          supportApiProvider.overrideWithValue(api),
          myEsimsProvider.overrideWith((ref) async => const []),
          featuredPackagesProvider.overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(
          home: TicketThreadScreen(
              ticketId: _ticketId,
              initialDraft: "I'd like to talk to a human agent."),
        ),
      ));
      await tester.pumpAndSettle();
      final field = tester
          .widget<TextField>(find.byKey(const ValueKey('ticket-reply-field')));
      expect(field.controller!.text, "I'd like to talk to a human agent.");
      expect(api.lastReplyBody, isNull); // nothing was sent
    });
  });

  group('FR-R21: chat v2', () {
    SupportTicket withAi(bool? ai, {String status = 'ANSWERED'}) =>
        SupportTicket(
          id: _ticketId,
          reference: 'TKT-TEST-1',
          subject: 'My eSIM is not working',
          category: 'ESIM',
          status: status,
          messages: const [],
          aiEnabled: ai,
        );

    Widget composeApp(_FakeSupportApi api) => ProviderScope(
          overrides: [
            supportApiProvider.overrideWithValue(api),
            myEsimsProvider.overrideWith((ref) async => const []),
            featuredPackagesProvider.overrideWith((ref) async => const []),
          ],
          child: const MaterialApp(home: TicketThreadScreen()),
        );

    testWidgets('AI on: header says "AI Assistant • Online", no banner',
        (tester) async {
      await tester.pumpWidget(_app(_FakeSupportApi(ticket: withAi(true))));
      await tester.pumpAndSettle();
      expect(find.text('Triptel Support'), findsOneWidget);
      expect(find.text('AI Assistant • Online'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-human-banner')), findsNothing);
      expect(find.byKey(const ValueKey('chat-menu')), findsOneWidget);
    });

    testWidgets(
        'a person took over: "Human Support", the banner, no handover menu',
        (tester) async {
      await tester.pumpWidget(_app(_FakeSupportApi(ticket: withAi(false))));
      await tester.pumpAndSettle();
      expect(find.text('Human Support'), findsOneWidget);
      expect(find.text("You're now chatting with a real support agent."),
          findsOneWidget);
      // FR-F11: the menu stays for Contact Support, without the handover.
      await tester.tap(find.byKey(const ValueKey('chat-menu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-talk-to-human')), findsNothing);
      expect(
          find.byKey(const ValueKey('chat-contact-support')), findsOneWidget);
    });

    testWidgets('FR-F11: the chat menu opens Contact Support', (tester) async {
      await tester.pumpWidget(_app(_FakeSupportApi(ticket: withAi(true))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-contact-support')));
      await tester.pumpAndSettle();
      expect(find.text('contact-support-placeholder'), findsOneWidget);
    });

    testWidgets('ai_enabled unknown: no mode is claimed', (tester) async {
      await tester.pumpWidget(_app(_FakeSupportApi(ticket: withAi(null))));
      await tester.pumpAndSettle();
      expect(find.text('Triptel Support'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-header-mode')), findsNothing);
      expect(find.byKey(const ValueKey('chat-human-banner')), findsNothing);
    });

    testWidgets('the AI welcome lists the six quick replies', (tester) async {
      await tester.pumpWidget(composeApp(_FakeSupportApi()));
      await tester.pumpAndSettle();
      expect(find.text("Hi! I'm Triptel AI 👋"), findsOneWidget);
      for (final r in aiQuickReplies) {
        await tester.scrollUntilVisible(find.text(r.text), 80,
            scrollable: find
                .descendant(
                    of: find.byKey(const ValueKey('new-chat-placeholder')),
                    matching: find.byType(Scrollable))
                .first);
        expect(find.text(r.text), findsOneWidget);
      }
    });

    testWidgets('a quick reply is sent verbatim as the first message',
        (tester) async {
      final api = _FakeSupportApi();
      await tester.pumpWidget(composeApp(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-quick-reply-1')));
      await tester.pumpAndSettle();
      expect(api.createTicketCalls, 1);
      expect(api.lastCreateBody, aiQuickReplies[1].text);
    });

    testWidgets(
        'Talk to a human -> Connect sends the request alone; what was typed '
        'stays in the box', (tester) async {
      final api = _FakeSupportApi(ticket: withAi(true));
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('ticket-reply-field')), 'half a thought');

      await tester.tap(find.byKey(const ValueKey('chat-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Talk to a human'));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('chat-handover-dialog')), findsOneWidget);
      expect(find.textContaining('under 1 minute'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('chat-handover-connect')));
      await tester.pumpAndSettle();
      expect(api.lastReplyBody, "I'd like to talk to a human agent.");
      final field = tester
          .widget<TextField>(find.byKey(const ValueKey('ticket-reply-field')));
      expect(field.controller!.text, 'half a thought');
    });

    testWidgets('Continue with AI sends nothing', (tester) async {
      final api = _FakeSupportApi(ticket: withAi(true));
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Talk to a human'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-handover-continue-ai')));
      await tester.pumpAndSettle();
      expect(api.lastReplyBody, isNull);
    });

    Future<void> openHandover(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('chat-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Talk to a human'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-handover-connect')));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'the handover never carries a pending photo, which stays in the '
        'composer', (tester) async {
      final api = _FakeSupportApi(ticket: withAi(true));
      await tester
          .pumpWidget(_app(api, picker: () async => '/tmp/receipt.jpg'));
      await tester.pumpAndSettle();
      await tester.tap(
          find.byKey(const ValueKey('ticket-reply-add-attachment-button')));
      await tester.pumpAndSettle();

      await openHandover(tester);
      expect(api.lastReplyBody, "I'd like to talk to a human agent.");
      expect(api.lastReplyFiles, isEmpty);
      expect(find.byKey(const ValueKey('ticket-reply-remove-attachment-0')),
          findsOneWidget);
    });

    testWidgets('a failed handover shows the error and touches nothing',
        (tester) async {
      final api = _FakeSupportApi(
        ticket: withAi(true),
        replyError:
            const ApiException(statusCode: 500, message: 'Server down.'),
      );
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('ticket-reply-field')), 'my question');
      await openHandover(tester);
      expect(find.text('Server down.'), findsOneWidget);
      final field = tester
          .widget<TextField>(find.byKey(const ValueKey('ticket-reply-field')));
      expect(field.controller!.text, 'my question');
      expect(find.byKey(const ValueKey('chat-menu')), findsOneWidget);
    });

    testWidgets('no handover item on a closed ticket', (tester) async {
      await tester.pumpWidget(
          _app(_FakeSupportApi(ticket: withAi(true, status: 'CLOSED'))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-menu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-talk-to-human')), findsNothing);
      expect(
          find.byKey(const ValueKey('chat-contact-support')), findsOneWidget);
    });

    testWidgets('compose-first: AI header, and the handover creates the chat',
        (tester) async {
      final api = _FakeSupportApi();
      await tester.pumpWidget(composeApp(api));
      await tester.pumpAndSettle();
      expect(find.text('AI Assistant • Online'), findsOneWidget);
      await openHandover(tester);
      expect(api.createTicketCalls, 1);
      expect(api.lastCreateBody, "I'd like to talk to a human agent.");
    });

    testWidgets('a quick reply goes alone and keeps what was typed',
        (tester) async {
      final api = _FakeSupportApi();
      await tester.pumpWidget(composeApp(api));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('ticket-reply-field')), 'mine');
      await tester.tap(find.byKey(const ValueKey('chat-quick-reply-0')));
      await tester.pumpAndSettle();
      expect(api.lastCreateBody, 'Choose a data package');
      final field = tester
          .widget<TextField>(find.byKey(const ValueKey('ticket-reply-field')));
      expect(field.controller!.text, 'mine');
    });
  });
  group('FR-F12 replying keeps the newest message in view', () {
    SupportTicket longThread() => _ticket(messages: [
          for (var i = 0; i < 14; i++)
            SupportMessage(
              id: 'm-$i',
              body: i.isEven
                  ? 'Customer question number $i about my Japan eSIM'
                  : 'AI answer number $i with a few lines of detail so the '
                      'bubble is tall enough to fill the screen quickly',
              isStaff: false,
              senderType: i.isEven ? 'CUSTOMER' : 'AI',
              author: i.isEven ? 'You' : 'AI Assistant',
              createdAt: DateTime.utc(2026, 12, 8, 10, i),
              attachments: const [],
              messageType: 'TEXT',
            ),
        ]);

    Future<void> openKeyboard(WidgetTester tester) async {
      // The keyboard grows over a few frames, like the real one.
      for (final h in [200.0, 500.0, 800.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: h);
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets(
        'opening the keyboard stays at the newest message, not an '
        'earlier AI one', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(_FakeSupportApi(ticket: longThread())));
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey('ticket-thread-messages'));
      ScrollPosition pos() => tester
          .state<ScrollableState>(
              find.descendant(of: list, matching: find.byType(Scrollable)))
          .position;
      expect(pos().pixels, pos().maxScrollExtent);

      await tester.tap(find.byKey(const ValueKey('ticket-reply-field')));
      await openKeyboard(tester);

      expect(pos().pixels, closeTo(pos().maxScrollExtent, 1));
      expect(find.text('Customer question number 12 about my Japan eSIM'),
          findsOneWidget);
      // The subject and Close step aside while typing.
      expect(find.byKey(const ValueKey('ticket-subject-header')), findsNothing);
      expect(find.byKey(const ValueKey('ticket-close-button')), findsNothing);

      // Closing the keyboard brings the header back and stays at the
      // newest message (it used to re-attach the list at the oldest).
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('ticket-subject-header')), findsOneWidget);
      expect(pos().pixels, greaterThan(0));
      expect(pos().pixels, closeTo(pos().maxScrollExtent, 1));
      expect(find.text('Customer question number 0 about my Japan eSIM'),
          findsNothing);
    });

    testWidgets('a slow drag up from the newest message stays up',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(_FakeSupportApi(ticket: longThread())));
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey('ticket-thread-messages'));
      ScrollPosition pos() => tester
          .state<ScrollableState>(
              find.descendant(of: list, matching: find.byType(Scrollable)))
          .position;
      expect(pos().pixels, pos().maxScrollExtent);

      final gesture = await tester.startGesture(tester.getCenter(list));
      for (var i = 0; i < 30; i++) {
        await gesture.moveBy(const Offset(0, 8));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(pos().maxScrollExtent - pos().pixels, greaterThan(150));
    });

    testWidgets('the keyboard opening and closing never rebuilds the list',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(_FakeSupportApi(ticket: longThread())));
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey('ticket-thread-messages'));
      ScrollableState scrollable() => tester.state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)));
      final before = scrollable();

      await tester.tap(find.byKey(const ValueKey('ticket-reply-field')));
      await openKeyboard(tester);
      expect(identical(scrollable(), before), isTrue);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      // A rebuilt list re-attaches at offset 0 -- the oldest message.
      expect(identical(scrollable(), before), isTrue);
    });

    testWidgets('a reader scrolled up into history is not yanked down',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(_FakeSupportApi(ticket: longThread())));
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey('ticket-thread-messages'));
      ScrollPosition pos() => tester
          .state<ScrollableState>(
              find.descendant(of: list, matching: find.byType(Scrollable)))
          .position;
      pos().jumpTo(0);
      await tester.pump();

      await openKeyboard(tester);
      expect(pos().pixels, 0);
    });
  });
}
