import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/storage/secure_store_provider.dart';
import '../../bootstrap/application/bootstrap_providers.dart';
import '../data/models/support_category.dart';
import '../data/models/support_ticket.dart';
import '../data/support_api.dart';
import '../../auth/application/auth_providers.dart';

final supportApiProvider = Provider<SupportApi>(
  (ref) => SupportApiImpl(ref.watch(apiClientProvider)),
);

/// FR-1101: the signed-in user's support tickets, newest activity first.
final supportTicketsProvider = FutureProvider<List<SupportTicket>>((ref) {
  ref.watch(sessionUserIdProvider);
  return ref.watch(supportApiProvider).getTickets();
});

/// FR-1102: the real category list (PARTNER already filtered out by
/// `SupportApi.getCategories` -- hidden in this customer app).
final supportCategoriesProvider = FutureProvider<List<SupportCategory>>((ref) {
  return ref.watch(supportApiProvider).getCategories();
});

/// FR-1103: a single ticket's full thread (`GET /support/tickets/{id}`).
final supportTicketProvider =
    FutureProvider.family<SupportTicket, String>((ref, id) {
  ref.watch(sessionUserIdProvider);
  return ref.watch(supportApiProvider).getTicket(id);
});

/// FR-C908: a single guest ticket's full thread (`GET
/// /support/guest/tickets/{id}?guest_token=`) -- reads the stored guest
/// token itself so call sites only need the ticket id, same shape as
/// [supportTicketProvider]. A missing token (shouldn't happen -- nothing
/// opens this without one) throws, surfacing as the screen's own error
/// state rather than a confusing 404.
final supportGuestTicketProvider =
    FutureProvider.family<SupportTicket, String>((ref, id) async {
  final token = await ref.watch(secureStoreProvider).readGuestToken();
  if (token == null) throw StateError('No guest session for ticket $id');
  return ref.watch(supportApiProvider).getGuestTicket(id, guestToken: token);
});
