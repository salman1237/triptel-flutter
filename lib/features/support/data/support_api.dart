import 'dart:typed_data';

import 'package:dio/dio.dart';
import '../../../core/network/absolute_url.dart';
import '../../../core/network/api_client.dart';
import 'models/support_attachment.dart';
import 'models/support_category.dart';
import 'models/support_ticket.dart';

abstract class SupportApi {
  /// `POST /support/tickets` (auth, multipart). `filePaths` is capped at 5
  /// server-side (API.md section 12); FR-410's own call site never sends
  /// `order_id` (the real FK UUID isn't available on its data path) or
  /// files, but FR-1102's does send files -- `order_id` is still never
  /// sent by this client, since no screen has a real order UUID to put
  /// there (`GET /orders/my-esims` doesn't return one either); the order
  /// is identified in [body]'s text instead.
  Future<SupportTicket> createTicket({
    required String subject,
    required String body,
    required String category,
    List<String> filePaths = const [],
  });

  /// `GET /support/tickets` (auth), up to 100, newest activity first.
  Future<List<SupportTicket>> getTickets();

  /// `GET /support/tickets/{id}` (auth) -- ticket + full `messages` thread.
  Future<SupportTicket> getTicket(String id);

  /// `POST /support/tickets/{id}/messages` (auth, multipart). Replying to
  /// a RESOLVED ticket reopens it; a CLOSED ticket rejects this with a 400
  /// (API.md section 12) -- surfaced to the caller as the real
  /// [ApiException] message, not guessed client-side. [sharedOrderId]/
  /// [sharedProductId] are mutually exclusive (FR-C903) -- the caller is
  /// responsible for never setting both.
  Future<SupportTicket> replyToTicket(
    String id, {
    required String body,
    List<String> filePaths = const [],
    String? sharedOrderId,
    String? sharedProductId,
  });

  /// `POST /support/tickets/{id}/close` (auth).
  Future<SupportTicket> closeTicket(String id);

  /// `GET /support/attachments/{id}` (auth) -- raw file bytes.
  Future<Uint8List> downloadAttachment(SupportAttachment attachment);

  /// `GET /support/categories` (public). `PARTNER` is filtered out of the
  /// result -- hidden in this customer app.
  Future<List<SupportCategory>> getCategories();

  /// FR-C908: `POST /support/guest/session` (public, no body) -- mints a
  /// new guest identity. Nothing is created server-side until a ticket is
  /// (API.md section 12); the caller persists the returned token itself.
  Future<String> startGuestSession();

  /// `POST /support/guest/tickets` (public, multipart). No `order_id`/
  /// `sharedOrderId` for guests -- order ownership can't be verified
  /// without an account (API.md section 12), so this never takes one.
  Future<SupportTicket> createGuestTicket({
    required String guestToken,
    required String subject,
    required String body,
    required String category,
    String? guestEmail,
    String? sharedProductId,
    List<String> filePaths = const [],
  });

  /// `POST /support/guest/tickets/{id}/messages` (public, multipart).
  Future<SupportTicket> replyToGuestTicket(
    String id, {
    required String guestToken,
    required String body,
    String? sharedProductId,
    List<String> filePaths = const [],
  });

  /// `GET /support/guest/tickets/{id}?guest_token=` (public) -- a wrong
  /// token or someone else's ticket 404s, same as "doesn't exist"
  /// (API.md section 12), surfaced as a normal [ApiException].
  Future<SupportTicket> getGuestTicket(String id, {required String guestToken});

  /// FR-C909: `POST /support/guest/claim` (auth, multipart) -- moves every
  /// ticket [guestToken] owns onto the signed-in account. Call once right
  /// after sign-in, fire-and-forget; never block sign-in on it.
  Future<int> claimGuestTickets(String guestToken);
}

class SupportApiImpl implements SupportApi {
  SupportApiImpl(this._client);

  final ApiClient _client;

  @override
  Future<SupportTicket> createTicket({
    required String subject,
    required String body,
    required String category,
    List<String> filePaths = const [],
  }) async {
    final response = await _client.post(
      '/support/tickets',
      data: FormData.fromMap({
        'subject': subject,
        'body': body,
        'category': category,
        if (filePaths.isNotEmpty)
          'files': [
            for (final path in filePaths) await MultipartFile.fromFile(path),
          ],
      }),
    );
    return SupportTicket.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<List<SupportTicket>> getTickets() async {
    final response = await _client.get('/support/tickets');
    return (response as List)
        .map((t) => SupportTicket.fromJson(t as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<SupportTicket> getTicket(String id) async {
    final response = await _client.get('/support/tickets/$id');
    return SupportTicket.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<SupportTicket> replyToTicket(
    String id, {
    required String body,
    List<String> filePaths = const [],
    String? sharedOrderId,
    String? sharedProductId,
  }) async {
    final response = await _client.post(
      '/support/tickets/$id/messages',
      data: FormData.fromMap({
        'body': body,
        if (sharedOrderId != null) 'shared_order_id': sharedOrderId,
        if (sharedProductId != null) 'shared_product_id': sharedProductId,
        if (filePaths.isNotEmpty)
          'files': [
            for (final path in filePaths) await MultipartFile.fromFile(path),
          ],
      }),
    );
    return SupportTicket.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<SupportTicket> closeTicket(String id) async {
    final response = await _client.post('/support/tickets/$id/close');
    return SupportTicket.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Uint8List> downloadAttachment(SupportAttachment attachment) =>
      // `attachment.url` is already absolute from the API root (`/api/v1/
      // support/attachments/<id>`, API.md section 12) -- resolve it with
      // `resolveApiUrl` like every other server-relative asset path, not
      // the `/api/v1`-inclusive API base URL, or the path doubles up.
      _client.getBytes(resolveApiUrl(attachment.url));

  @override
  Future<List<SupportCategory>> getCategories() async {
    final response = await _client.get('/support/categories');
    return (response as List)
        .where((c) => (c as Map<String, dynamic>)['value'] != 'PARTNER')
        .map((c) => SupportCategory.fromJson(c as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<String> startGuestSession() async {
    final response = await _client.post('/support/guest/session');
    return (response as Map<String, dynamic>)['guest_token'] as String;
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
    final response = await _client.post(
      '/support/guest/tickets',
      data: FormData.fromMap({
        'guest_token': guestToken,
        'subject': subject,
        'body': body,
        'category': category,
        if (guestEmail != null && guestEmail.isNotEmpty)
          'guest_email': guestEmail,
        if (sharedProductId != null) 'shared_product_id': sharedProductId,
        if (filePaths.isNotEmpty)
          'files': [
            for (final path in filePaths) await MultipartFile.fromFile(path),
          ],
      }),
    );
    return SupportTicket.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<SupportTicket> replyToGuestTicket(
    String id, {
    required String guestToken,
    required String body,
    String? sharedProductId,
    List<String> filePaths = const [],
  }) async {
    final response = await _client.post(
      '/support/guest/tickets/$id/messages',
      data: FormData.fromMap({
        'guest_token': guestToken,
        'body': body,
        if (sharedProductId != null) 'shared_product_id': sharedProductId,
        if (filePaths.isNotEmpty)
          'files': [
            for (final path in filePaths) await MultipartFile.fromFile(path),
          ],
      }),
    );
    return SupportTicket.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<SupportTicket> getGuestTicket(String id,
      {required String guestToken}) async {
    final response = await _client.get(
      '/support/guest/tickets/$id',
      query: {'guest_token': guestToken},
    );
    return SupportTicket.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<int> claimGuestTickets(String guestToken) async {
    final response = await _client.post(
      '/support/guest/claim',
      data: FormData.fromMap({'guest_token': guestToken}),
    );
    return (response as Map<String, dynamic>)['claimed'] as int;
  }
}
