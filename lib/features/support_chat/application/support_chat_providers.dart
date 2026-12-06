import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/env.dart';
import '../../../core/storage/secure_store_provider.dart';
import '../data/support_socket.dart';

/// FR-C901: one live [SupportSocket] per open ticket thread -- the
/// `useSupportSocket` equivalent of web's chat widget. Connects as soon
/// as the thread screen (FR-C902) starts watching it, and disposes (and
/// stops reconnecting) as soon as nothing watches it anymore.
final supportSocketProvider =
    Provider.autoDispose.family<SupportSocket, String>((ref, ticketId) {
  final secureStore = ref.watch(secureStoreProvider);
  final socket = SupportSocket(
    ticketId: ticketId,
    apiBaseUrl: Env.apiBaseUrl,
    tokenProvider: secureStore.readToken,
  );
  socket.connect();
  ref.onDispose(socket.dispose);
  return socket;
});

/// FR-C908: the same live ticket socket, but for a guest conversation --
/// auth travels as the stored guest token instead of the JWT (API.md
/// section 12's guest WS section), everything else about the contract
/// (reconnects, `4401`/`4403` handling) is identical.
final guestSupportSocketProvider =
    Provider.autoDispose.family<SupportSocket, String>((ref, ticketId) {
  final secureStore = ref.watch(secureStoreProvider);
  final socket = SupportSocket(
    ticketId: ticketId,
    apiBaseUrl: Env.apiBaseUrl,
    tokenProvider: secureStore.readGuestToken,
  );
  socket.connect();
  ref.onDispose(socket.dispose);
  return socket;
});
