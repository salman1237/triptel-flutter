import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/storage/secure_store_provider.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/auth_state.dart';
import 'support_providers.dart';

/// Guards [openSupportChat] against a rapid double-tap: without this, two
/// taps before the first `getTickets()` call resolves would both race to
/// push a route.
final openingSupportChatProvider = StateProvider<bool>((ref) => false);

/// FR-C904/FR-C905/FR-C908 (shared by Home and the Support tab, FR-R03):
/// opens the signed-in user's own open ticket thread, or the compose-first
/// "new chat" screen if none is open (anything but CLOSED counts as open).
/// Never creates a ticket itself -- the customer's first real message does
/// (an empty body 400s on the backend). A signed-out customer gets guest
/// mode: the stored guest ticket if any, else a fresh guest compose, never
/// the authed `getTickets()`.
///
/// FR-R20: [draft] is put in the chat's message box (not sent) -- e.g.
/// "I'd like to talk to a human agent." for Contact Support's agent card;
/// the customer sends it themselves.
Future<void> openSupportChat(BuildContext context, WidgetRef ref,
    {String? draft}) async {
  String withDraft(String path) => draft == null
      ? path
      : Uri(path: path, queryParameters: {'draft': draft}).toString();
  if (ref.read(openingSupportChatProvider)) return;
  ref.read(openingSupportChatProvider.notifier).state = true;
  try {
    // An auth error (offline at launch) is not "signed out": a stored
    // session may be fine once the network is back. Try once more, and
    // never send a signed-in customer down the guest path because of it.
    var auth = ref.read(authNotifierProvider);
    if (auth.hasError && !auth.hasValue) {
      ref.invalidate(authNotifierProvider);
      try {
        await ref.read(authNotifierProvider.future);
      } catch (_) {
        // Handled below.
      }
      auth = ref.read(authNotifierProvider);
    }
    if (auth.hasError && !auth.hasValue) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              "We couldn't reach Triptel. Check your connection and try again.")));
      return;
    }
    final authState = auth.valueOrNull;
    if (authState is! AuthAuthenticated) {
      final guestTicketId =
          await ref.read(secureStoreProvider).readGuestTicketId();
      if (!context.mounted) return;
      context.push(withDraft(guestTicketId != null
          ? '/support/guest/$guestTicketId'
          : '/support/guest'));
      return;
    }
    final tickets = await ref.read(supportApiProvider).getTickets();
    String? openTicketId;
    for (final t in tickets) {
      if (t.status != 'CLOSED') {
        openTicketId = t.id;
        break;
      }
    }
    if (!context.mounted) return;
    context.push(withDraft(
        openTicketId != null ? '/support/$openTicketId' : '/support/chat'));
  } on ApiException catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(e.message)));
  } finally {
    ref.read(openingSupportChatProvider.notifier).state = false;
  }
}
