import '../data/models/support_message.dart';

/// FR-G04: after the customer sends, when to re-read the ticket in case the
/// reply's socket broadcast was missed (offsets from the send). The first
/// message of a new chat is the common case: the backend's AI starts
/// replying while the app is still opening the ticket's socket, and the
/// socket reports "connected" before its handshake has finished, so a fast
/// reply is broadcast to nobody. Four cheap GETs in 30 s, stopped as soon
/// as a reply shows up.
const replyRefetchSchedule = [
  Duration(seconds: 3),
  Duration(seconds: 8),
  Duration(seconds: 15),
  Duration(seconds: 30),
];

/// The ids of the replies (anything not from the customer) already in
/// [messages] -- taken at send time, so a later reply is any id not in it.
Set<String> replyIds(Iterable<SupportMessage> messages) => {
      for (final m in messages)
        if (m.senderType != 'CUSTOMER') m.id
    };

/// FR-G04: whether a reply (AI or staff) newer than the send has arrived.
/// Compared by id, not timestamp: the device clock and the server's differ.
bool replyArrived(Iterable<SupportMessage> messages, Set<String> knownAtSend) =>
    messages
        .any((m) => m.senderType != 'CUSTOMER' && !knownAtSend.contains(m.id));
