import '../../../core/format/day_count.dart';
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/money/currency_format.dart';
import '../../../core/money/currency_providers.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../../core/storage/secure_store_provider.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../checkout/presentation/checkout_review_screen.dart';
import '../../support_chat/application/support_chat_providers.dart';
import '../../support_chat/data/support_socket.dart';
import '../../support_chat/presentation/share_picker_sheet.dart';
import '../application/reply_watch.dart';
import '../application/support_attachment_opener.dart';
import '../application/support_image_picker.dart';
import '../application/support_providers.dart';
import '../application/ticket_status_chip.dart';
import '../data/models/shared_order.dart';
import '../data/models/shared_product.dart';
import '../data/models/support_message.dart';
import '../data/models/support_ticket.dart';
import 'chat_v2_widgets.dart';

const _maxAttachments = 5;

/// How long after the last `typing` event the indicator clears, if no
/// further one arrives (API.md section 12: "the recipient clears its own
/// typing indicator ~3s after the last one arrives" -- matches web).
const _typingClearDelay = Duration(seconds: 3);

/// Throttle for this side's own outbound typing pings while the reply
/// field is being edited -- avoids a frame on every keystroke.
const _typingSendThrottle = Duration(seconds: 2);

/// FR-1103/FR-C902: a single ticket's thread -- messages (You/Support)
/// with avatars, each message's attachments downloaded with the real auth
/// header (API.md section 12 -- `GET /support/attachments/{id}`), a reply
/// box with files (hidden once CLOSED), a Close action, a resolved
/// banner, and -- live, via `SupportSocket` -- new messages and a "Support
/// is typing" indicator without polling. Replaces the FR-1101-1103
/// REST-only version with the now-live chat contract (same `SupportTicket`/
/// `SupportMessage` backend, not a new system -- Functional_Requirements.md
/// section O).
///
/// FR-C905: a `null` [ticketId] is the compose-first "new chat" state (no
/// ticket exists yet -- Home's "Chat with Support" lands here instead of
/// calling `createTicket(body: '')`, which the backend 400s on). The
/// customer's first send creates the ticket for real
/// (`SupportApi.createTicket`, never an empty body); this screen then
/// continues as the live thread for the new id, same as if it had been
/// opened with one from the start.
///
/// FR-C908: [isGuest] true is the same compose-first/live-thread shape for
/// a signed-out customer, routed through the guest endpoints (own ticket
/// create/reply/load, own socket auth via the stored guest token) instead
/// of the authed ones -- never both at once, so nothing here reads
/// [ticketId] and [isGuest] in a way that would mix a guest ticket id with
/// an authed call or vice versa.
class TicketThreadScreen extends ConsumerStatefulWidget {
  const TicketThreadScreen(
      {super.key, this.ticketId, this.isGuest = false, this.initialDraft});

  final String? ticketId;
  final bool isGuest;

  /// FR-R20: text placed in the message box on open (never auto-sent).
  final String? initialDraft;

  @override
  ConsumerState<TicketThreadScreen> createState() => _TicketThreadScreenState();
}

class _TicketThreadScreenState extends ConsumerState<TicketThreadScreen> {
  final _replyController = TextEditingController();
  final _guestEmailController = TextEditingController();
  final _scrollController = ScrollController();

  /// FR-F12: whether the reader is at the newest message. When the
  /// keyboard opens it shrinks the list from the bottom; without re-pinning,
  /// an older (AI) message fills the view while the customer types.
  bool _stickToBottom = true;
  double _lastKeyboardInset = 0;
  final List<String> _attachmentPaths = [];
  final List<SupportMessage> _liveMessages = [];
  ShareSelection? _pendingShare;
  bool _sending = false;
  bool _closing = false;
  String? _error;
  bool _staffTyping = false;
  Timer? _typingClearTimer;
  DateTime? _lastTypingSentAt;
  StreamSubscription<SupportSocketEvent>? _socketSub;

  /// FR-G04: set after a send until a reply (AI or staff) shows up or the
  /// fallback schedule runs out -- the reply ids already known at the send.
  Set<String>? _awaitingReplyKnown;
  final List<Timer> _replyTimers = [];

  /// `null` until FR-C905's compose-first first send creates the real
  /// ticket -- everything below falls back to [widget.ticketId] via this
  /// getter so the rest of the class never has to branch on which one.
  String? _ticketId;
  String? get _currentTicketId => _ticketId ?? widget.ticketId;

  @override
  void initState() {
    super.initState();
    final id = widget.ticketId;
    if (id != null) _connectSocket(id);
    // Before the listener, so a prefilled draft sends no typing event.
    _replyController.text = widget.initialDraft ?? '';
    _replyController.addListener(_onReplyTextChanged);
    _scrollController.addListener(_trackStickToBottom);
  }

  void _trackStickToBottom() {
    final p = _scrollController.position;
    _stickToBottom = p.pixels >= p.maxScrollExtent - 64;
  }

  /// FR-F12: the list's viewport or content changed size (keyboard, the
  /// subject header collapsing/expanding, a taller bubble): a reader at the
  /// newest message stays there.
  ///
  /// `ScrollMetricsNotification` also fires on every scroll frame, so this
  /// acts only when the list's size really changed (content extent or
  /// viewport), and never while the user is scrolling -- otherwise a reader
  /// at the bottom could not drag up into history.
  double? _lastMaxExtent;
  double? _lastViewport;

  void _onListMetricsChanged(ScrollMetrics m) {
    final sizeChanged = m.maxScrollExtent != _lastMaxExtent ||
        m.viewportDimension != _lastViewport;
    _lastMaxExtent = m.maxScrollExtent;
    _lastViewport = m.viewportDimension;
    if (!sizeChanged || !_stickToBottom) return;
    final userScrolling = _scrollController.hasClients &&
        _scrollController.position.isScrollingNotifier.value;
    if (userScrolling) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final p = _scrollController.position;
      if (p.pixels != p.maxScrollExtent) p.jumpTo(p.maxScrollExtent);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// FR-F12: keep the newest message in view while the keyboard opens (the
  /// inset grows over several frames; each build re-pins).
  void _keepBottomOnKeyboard(double inset) {
    if (inset == _lastKeyboardInset) return;
    _lastKeyboardInset = inset;
    // Opening shrinks the list from the bottom; closing brings the subject
    // header back. Either way a reader at the newest message stays there.
    if (_stickToBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToEnd(1));
    }
  }

  /// Keeps this ticket's socket alive for as long as the screen listens,
  /// and follows it if the provider ever hands out a new instance.
  ProviderSubscription<SupportSocket>? _socketKeepAlive;

  /// FR-G04: listen through `listenManual`, never a bare `ref.read`. The
  /// socket provider is autoDispose: after a new chat's first message
  /// created the ticket, a `read` here built a socket nothing was watching
  /// yet, Riverpod disposed it at the end of the frame, and the build's
  /// `watch` made a second one -- while this screen stayed subscribed to the
  /// dead first one. Every live reply in a brand-new chat was lost until
  /// the customer reopened it.
  void _connectSocket(String ticketId) {
    _socketKeepAlive?.close();
    _socketKeepAlive = ref.listenManual<SupportSocket>(
      widget.isGuest
          ? guestSupportSocketProvider(ticketId)
          : supportSocketProvider(ticketId),
      (previous, socket) {
        _socketSub?.cancel();
        _socketSub = socket.events.listen(_onSocketEvent);
      },
      fireImmediately: true,
    );
  }

  void _onSocketEvent(SupportSocketEvent event) {
    if (!mounted) return;
    switch (event) {
      case SupportSocketMessage(message: final message):
        setState(() {
          if (!_liveMessages.any((m) => m.id == message.id)) {
            _liveMessages.add(message);
          }
        });
        // FR-F12: follow new messages only for a reader already at the
        // newest one -- or for the customer's own send. Someone scrolled up
        // into history is not pulled down by every reply.
        if (message.senderType == 'CUSTOMER') {
          _stickToBottom = true; // their own send always goes to the end
          _scrollToBottom();
        } else if (_stickToBottom) {
          _scrollToBottom();
        }
        // FR-R21: an AI reply may be its handoff (the backend then turns
        // `ai_enabled` off, and the socket doesn't carry it) -- one refetch
        // keeps the header/banner/menu true. Staff messages need none: see
        // [_effectiveAiEnabled].
        final id = _currentTicketId;
        if (message.senderType == 'AI' && id != null) {
          if (widget.isGuest) {
            ref.invalidate(supportGuestTicketProvider(id));
          } else {
            ref.invalidate(supportTicketProvider(id));
          }
        }
      case SupportSocketTyping(from: 'staff'):
        setState(() => _staffTyping = true);
        _typingClearTimer?.cancel();
        _typingClearTimer = Timer(_typingClearDelay, () {
          if (mounted) setState(() => _staffTyping = false);
        });
      case SupportSocketTyping():
        break; // this app is customer-only; a non-staff sender never occurs
      case SupportSocketReconnected():
        // The socket is never the only source of truth (API.md section
        // 12) -- re-fetch to catch anything sent while disconnected.
        final id = _currentTicketId;
        if (id != null) {
          if (widget.isGuest) {
            ref.invalidate(supportGuestTicketProvider(id));
          } else {
            ref.invalidate(supportTicketProvider(id));
          }
        }
      case SupportSocketStatusChanged():
        break; // no connection-status UI for this FR
    }
  }

  /// Everything this screen currently shows for [ticketId]: the REST list
  /// plus anything the socket delivered since.
  List<SupportMessage> _knownMessages(String ticketId) {
    final ticket = (widget.isGuest
            ? ref.read(supportGuestTicketProvider(ticketId))
            : ref.read(supportTicketProvider(ticketId)))
        .valueOrNull;
    return [...?ticket?.messages, ..._liveMessages];
  }

  void _refetchTicket(String ticketId) {
    if (widget.isGuest) {
      ref.invalidate(supportGuestTicketProvider(ticketId));
    } else {
      ref.invalidate(supportTicketProvider(ticketId));
    }
  }

  /// FR-G04: a send was accepted -- show the reply as "on its way" and
  /// re-read the ticket on [replyRefetchSchedule] in case its socket
  /// broadcast never reaches this device.
  void _startAwaitingReply(String ticketId, Set<String> knownAtSend) {
    _stopAwaitingReply(rebuild: false);
    setState(() => _awaitingReplyKnown = knownAtSend);
    for (final (i, delay) in replyRefetchSchedule.indexed) {
      _replyTimers.add(Timer(delay, () {
        if (!mounted || _awaitingReplyKnown == null) return;
        _refetchTicket(ticketId);
        if (i == replyRefetchSchedule.length - 1) _stopAwaitingReply();
      }));
    }
  }

  void _stopAwaitingReply({bool rebuild = true}) {
    for (final t in _replyTimers) {
      t.cancel();
    }
    _replyTimers.clear();
    if (_awaitingReplyKnown == null) return;
    if (rebuild && mounted) {
      setState(() => _awaitingReplyKnown = null);
    } else {
      _awaitingReplyKnown = null;
    }
  }

  void _onReplyTextChanged() {
    final id = _currentTicketId;
    if (id == null) return; // FR-C905: no ticket/socket yet in compose mode
    final now = DateTime.now();
    if (_lastTypingSentAt != null &&
        now.difference(_lastTypingSentAt!) < _typingSendThrottle) {
      return;
    }
    _lastTypingSentAt = now;
    final socket = widget.isGuest
        ? ref.read(guestSupportSocketProvider(id))
        : ref.read(supportSocketProvider(id));
    socket.sendTyping();
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      if (!jump) {
        // The lazy list only knows its true end once it has laid out
        // toward it: animate to the estimate, then settle on the real end.
        _scrollController
            .animateTo(
              _scrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
            )
            .then((_) => _jumpToEnd(3));
        return;
      }
      _jumpToEnd(3);
    });
  }

  /// A lazily built list only learns its true height as it builds toward
  /// the end, so re-check for a few frames until the bottom really is the
  /// bottom.
  void _jumpToEnd(int framesLeft) {
    if (!mounted || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    position.jumpTo(position.maxScrollExtent);
    if (framesLeft > 0) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _jumpToEnd(framesLeft - 1));
    }
  }

  /// Newest message id seen from a REST load, so a (re)fetch that brings
  /// something newer scrolls to it -- on open, on resume (reconnect
  /// refetch), and after a handoff refetch.
  String? _newestLoadedId;

  void _onTicketLoaded(AsyncValue<SupportTicket> next) {
    final messages = next.valueOrNull?.messages;
    if (messages == null || messages.isEmpty) return;
    final newest =
        messages.reduce((a, b) => b.createdAt.isAfter(a.createdAt) ? b : a);
    if (newest.id == _newestLoadedId) return;
    final firstLoad = _newestLoadedId == null;
    _newestLoadedId = newest.id;
    // FR-F12: a refetch (an AI reply, a reconnect) follows only a reader
    // already at the newest message; the customer's own send always does.
    if (firstLoad) {
      _scrollToBottom(jump: true);
    } else if (newest.senderType == 'CUSTOMER') {
      _stickToBottom = true;
      _scrollToBottom();
    } else if (_stickToBottom) {
      _scrollToBottom();
    }
  }

  @override
  void dispose() {
    _socketSub?.cancel();
    _socketKeepAlive?.close();
    _typingClearTimer?.cancel();
    _stopAwaitingReply(rebuild: false);
    _replyController.removeListener(_onReplyTextChanged);
    _scrollController.removeListener(_trackStickToBottom);
    _replyController.dispose();
    _guestEmailController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _addAttachment() async {
    if (_attachmentPaths.length >= _maxAttachments) return;
    final path = await ref.read(supportImagePickerProvider)();
    if (path != null) setState(() => _attachmentPaths.add(path));
  }

  void _removeAttachment(int index) {
    setState(() => _attachmentPaths.removeAt(index));
  }

  /// FR-C903: a picker over the user's own orders or the catalog --
  /// `shared_order_id`/`shared_product_id` are mutually exclusive
  /// (API.md section 12), so picking one always replaces the other.
  /// FR-C908: a guest can share a package but never an order (order
  /// ownership can't be verified without an account) -- the picker hides
  /// its own "My orders" tab in that case.
  Future<void> _pickShare() async {
    final selection =
        await showSharePickerSheet(context, isGuest: widget.isGuest);
    if (selection != null) setState(() => _pendingShare = selection);
  }

  void _clearShare() => setState(() => _pendingShare = null);

  /// Sends one message with an explicit [text]. [withExtras]: include the
  /// composer's pending files/share (the composer's own send). FR-R21's
  /// canned messages (handover, quick replies) pass false -- they go out
  /// alone and never touch the composer, so whatever the customer was
  /// writing (text, photo, share) stays put. True on success.
  Future<bool> _send(String text, {required bool withExtras}) async {
    if (_sending) return false;
    final ticketId = _currentTicketId;
    final files = withExtras ? List.of(_attachmentPaths) : <String>[];
    final share = withExtras ? _pendingShare : null;
    final knownReplies =
        ticketId == null ? <String>{} : replyIds(_knownMessages(ticketId));
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      if (ticketId == null) {
        await _createTicketFromFirstMessage(text, files);
      } else if (widget.isGuest) {
        final token = await ref.read(secureStoreProvider).readGuestToken();
        await ref.read(supportApiProvider).replyToGuestTicket(
              ticketId,
              guestToken: token!,
              body: text,
              filePaths: files,
              sharedProductId: share is ShareProductSelection
                  ? share.package.productId
                  : null,
            );
        ref.invalidate(supportGuestTicketProvider(ticketId));
      } else {
        await ref.read(supportApiProvider).replyToTicket(
              ticketId,
              body: text,
              filePaths: files,
              sharedOrderId:
                  share is ShareOrderSelection ? share.esim.orderId : null,
              sharedProductId: share is ShareProductSelection
                  ? share.package.productId
                  : null,
            );
        ref.invalidate(supportTicketsProvider);
        ref.invalidate(supportTicketProvider(ticketId));
      }
      final sentTo = _currentTicketId;
      if (sentTo != null && mounted) _startAwaitingReply(sentTo, knownReplies);
      return true;
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _reply() async {
    final ticketId = _currentTicketId;
    if (ticketId == null) {
      // FR-C905: compose mode never offers sharing, so the only way to
      // send something is text and/or a file.
      if (_replyController.text.trim().isEmpty && _attachmentPaths.isEmpty) {
        setState(() => _error = 'Write a message first.');
        return;
      }
    } else if (_replyController.text.trim().isEmpty && _pendingShare == null) {
      // A share-only message with no extra text is valid (API.md section
      // 12's documented empty-`body` fix) -- only block a genuinely empty
      // send (no text, no share).
      setState(() => _error = 'Write a reply first.');
      return;
    }
    final sent = await _send(_replyController.text.trim(), withExtras: true);
    if (!sent || !mounted) return;
    _replyController.clear();
    setState(() {
      _attachmentPaths.clear();
      _pendingShare = null;
    });
  }

  /// FR-C905: the customer's first message in compose mode creates the
  /// real ticket (`body` is never empty here -- guarded in [_reply]) --
  /// `subject` is the message's first line, cut to 60 chars, or the
  /// generic fallback when that first line is too short to be a useful
  /// subject on its own. FR-C908: a guest mints a session token first (if
  /// none is stored yet -- nothing is created server-side until a ticket
  /// is, API.md section 12) and persists the resulting ticket id as the
  /// one active guest conversation.
  Future<void> _createTicketFromFirstMessage(
      String text, List<String> files) async {
    final firstLine = text.split('\n').first.trim();
    final subject = firstLine.length >= 3
        ? (firstLine.length > 60 ? firstLine.substring(0, 60) : firstLine)
        : 'Chat with Support';
    if (widget.isGuest) {
      final secureStore = ref.read(secureStoreProvider);
      var token = await secureStore.readGuestToken();
      if (token == null) {
        token = await ref.read(supportApiProvider).startGuestSession();
        await secureStore.saveGuestToken(token);
      }
      final created = await ref.read(supportApiProvider).createGuestTicket(
            guestToken: token,
            subject: subject,
            body: text,
            category: 'OTHER',
            guestEmail: _guestEmailController.text.trim(),
            filePaths: files,
          );
      await secureStore.saveGuestTicketId(created.id);
      if (!mounted) return;
      setState(() => _ticketId = created.id);
      _connectSocket(created.id);
      return;
    }
    final created = await ref.read(supportApiProvider).createTicket(
          subject: subject,
          body: text,
          category: 'OTHER',
          filePaths: files,
        );
    ref.invalidate(supportTicketsProvider);
    if (!mounted) return;
    setState(() => _ticketId = created.id);
    _connectSocket(created.id);
  }

  Future<void> _close() async {
    // FR-C908: no guest close endpoint exists (API.md section 12) -- the
    // Close button is never shown in guest mode, this is just a guard.
    if (widget.isGuest) return;
    final ticketId = _currentTicketId;
    if (ticketId == null) return;
    setState(() => _closing = true);
    try {
      await ref.read(supportApiProvider).closeTicket(ticketId);
      ref.invalidate(supportTicketsProvider);
      ref.invalidate(supportTicketProvider(ticketId));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _closing = false);
    }
  }

  /// FR-R21: the chat's real mode. A live staff message means a person has
  /// the chat -- the backend turns `ai_enabled` off in the same transaction
  /// as a staff message (support_svc.post_message) -- so no refetch is
  /// needed for that; otherwise the ticket's own `ai_enabled`.
  bool? _effectiveAiEnabled(SupportTicket? ticket) {
    final ai = ticket?.aiEnabled;
    // Only until a refetch includes that staff message: from then on the
    // server's own value rules (staff can hand a chat back to the AI).
    final restIds = {for (final m in ticket?.messages ?? const []) m.id};
    final unseenStaff =
        _liveMessages.any((m) => m.isStaff && !restIds.contains(m.id));
    if (ai == true && unseenStaff) return false;
    return ai;
  }

  /// FR-R21 (p30): confirm, then send [humanHandoverMessage] on its own --
  /// the backend AI hands off on it. The composer is left exactly as it
  /// was; on failure the error shows and the menu offers it again.
  Future<void> _talkToHuman() async {
    if (_sending) return;
    final confirmed = await showHumanHandoverDialog(context);
    if (!confirmed || !mounted) return;
    await _send(humanHandoverMessage, withExtras: false);
  }

  /// FR-R21 (p26): a quick reply goes out alone, verbatim.
  void _sendQuickReply(String text) => _send(text, withExtras: false);

  /// FR-R21 menu; FR-F11: Contact Support (email/phone/WhatsApp) left the
  /// Support tab's tiles, so the chat menu is where it stays reachable.
  List<Widget> _chatActions({required bool humanAlready}) => [
        PopupMenuButton<String>(
          key: const ValueKey('chat-menu'),
          tooltip: 'More',
          onSelected: (value) => switch (value) {
            'human' => _talkToHuman(),
            _ => context.push('/support/contact'),
          },
          itemBuilder: (_) => [
            if (!humanAlready)
              const PopupMenuItem(
                key: ValueKey('chat-talk-to-human'),
                value: 'human',
                child: Text('Talk to a human'),
              ),
            const PopupMenuItem(
              key: ValueKey('chat-contact-support'),
              value: 'contact',
              child: Text('Other ways to contact us'),
            ),
          ],
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final ticketId = _currentTicketId;
    if (ticketId == null) {
      // FR-C905: compose-first -- no ticket to fetch or connect a socket
      // for yet.
      return TriptelScaffold(
        key: const ValueKey('ticket-thread-screen'),
        // A new ticket starts with the AI on (backend default) -- FR-R21.
        appBar: AppBar(
          titleSpacing: 0,
          title: const ChatHeaderTitle(aiEnabled: true),
          actions: _chatActions(humanAlready: false),
        ),
        scrollable: false,
        body: _NewChatCompose(
          replyController: _replyController,
          guestEmailController: widget.isGuest ? _guestEmailController : null,
          attachmentPaths: _attachmentPaths,
          sending: _sending,
          error: _error,
          onAddAttachment: _addAttachment,
          onRemoveAttachment: _removeAttachment,
          onSend: _reply,
          onQuickReply: _sendQuickReply,
        ),
      );
    }

    final ticketProvider = widget.isGuest
        ? supportGuestTicketProvider(ticketId)
        : supportTicketProvider(ticketId);
    final ticketAsync = ref.watch(ticketProvider);
    // Open at the newest message, and follow any newer one a refetch
    // brings (only a new newest id scrolls).
    _onTicketLoaded(ticketAsync); // idempotent; scrolls post-frame
    // Keeps the autoDispose socket alive (and connected) for as long as
    // this screen is on-screen; torn down automatically once it isn't.
    if (widget.isGuest) {
      ref.watch(guestSupportSocketProvider(ticketId));
    } else {
      ref.watch(supportSocketProvider(ticketId));
    }

    final aiEnabled = _effectiveAiEnabled(ticketAsync.valueOrNull);
    final known = _awaitingReplyKnown;
    if (known != null &&
        replyArrived(
            [...?ticketAsync.valueOrNull?.messages, ..._liveMessages], known)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _stopAwaitingReply());
    }
    // FR-G04: while a reply is due, say who is answering: the AI (when it
    // has the chat) is the one that answers within seconds.
    final aiReplyDue = known != null && aiEnabled != false;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    _keepBottomOnKeyboard(keyboardInset);

    return TriptelScaffold(
      key: const ValueKey('ticket-thread-screen'),
      appBar: AppBar(
        titleSpacing: 0,
        title: ChatHeaderTitle(aiEnabled: aiEnabled),
        actions: _chatActions(
            humanAlready: aiEnabled == false ||
                ticketAsync.valueOrNull?.status == 'CLOSED' ||
                ticketAsync.valueOrNull == null),
      ),
      scrollable: false,
      body: switch (ticketAsync) {
        AsyncData(:final value) => _Thread(
            ticket: value,
            aiEnabled: aiEnabled,
            keyboardOpen: keyboardInset > 0,
            onListMetricsChanged: _onListMetricsChanged,
            liveMessages: _liveMessages,
            staffTyping: _staffTyping || aiReplyDue,
            typingLabel:
                aiReplyDue && !_staffTyping ? 'Triptel AI is typing' : null,
            scrollController: _scrollController,
            replyController: _replyController,
            attachmentPaths: _attachmentPaths,
            pendingShare: _pendingShare,
            sending: _sending,
            closing: _closing,
            error: _error,
            onAddAttachment: _addAttachment,
            onRemoveAttachment: _removeAttachment,
            onPickShare: _pickShare,
            onClearShare: _clearShare,
            onReply: _reply,
            // FR-C908: no guest close endpoint exists -- omit the button
            // entirely rather than show one that would just error.
            onClose: widget.isGuest ? null : _close,
          ),
        AsyncError() => Center(
            child: ErrorState(
              message: "We couldn't load this ticket.",
              onRetry: () => widget.isGuest
                  ? ref.invalidate(supportGuestTicketProvider(ticketId))
                  : ref.invalidate(supportTicketProvider(ticketId)),
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

/// FR-C905: the compose-first state -- no ticket, no messages, no status
/// chip/Close button/share picker (nothing to share from yet), just a
/// prompt and the same reply row shape as [_Thread]'s. Reuses `_Thread`'s
/// `ticket-reply-*` keys since it's conceptually the same control, only
/// before any ticket exists.
class _NewChatCompose extends StatelessWidget {
  const _NewChatCompose({
    required this.replyController,
    this.guestEmailController,
    required this.attachmentPaths,
    required this.sending,
    required this.error,
    required this.onAddAttachment,
    required this.onRemoveAttachment,
    required this.onSend,
    required this.onQuickReply,
  });

  final TextEditingController replyController;

  /// FR-C908: non-null only in guest mode -- shows an "Email (optional)"
  /// field above the reply row on the guest's first message.
  final TextEditingController? guestEmailController;
  final List<String> attachmentPaths;
  final bool sending;
  final String? error;
  final VoidCallback onAddAttachment;
  final void Function(int) onRemoveAttachment;
  final VoidCallback onSend;
  final ValueChanged<String> onQuickReply;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: AiWelcome(
            enabled: !sending,
            onQuickReply: onQuickReply,
          ),
        ),
        if (guestEmailController != null) ...[
          TextField(
            key: const ValueKey('ticket-guest-email-field'),
            controller: guestEmailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(hintText: 'Email (optional)'),
          ),
          const SizedBox(height: 8),
        ],
        if (error != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(error!,
                style: AppTypography.caption(color: AppColors.danger)),
          ),
          const SizedBox(height: 8),
        ],
        for (var i = 0; i < attachmentPaths.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(attachmentPaths[i].split('/').last,
                      style: AppTypography.caption()),
                ),
                IconButton(
                  key: ValueKey('ticket-reply-remove-attachment-$i'),
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => onRemoveAttachment(i),
                ),
              ],
            ),
          ),
        ChatComposer(
          controller: replyController,
          hintText: 'Ask me anything',
          sending: sending,
          onSend: onSend,
          onAddAttachment:
              attachmentPaths.length < _maxAttachments ? onAddAttachment : null,
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _Thread extends StatelessWidget {
  const _Thread({
    required this.ticket,
    required this.aiEnabled,
    this.keyboardOpen = false,
    this.onListMetricsChanged,
    required this.liveMessages,
    required this.staffTyping,
    this.typingLabel,
    required this.scrollController,
    required this.replyController,
    required this.attachmentPaths,
    required this.pendingShare,
    required this.sending,
    required this.closing,
    required this.error,
    required this.onAddAttachment,
    required this.onRemoveAttachment,
    required this.onPickShare,
    required this.onClearShare,
    required this.onReply,
    required this.onClose,
  });

  final SupportTicket ticket;

  /// FR-R21: the effective mode (see `_effectiveAiEnabled`).
  final bool? aiEnabled;

  /// FR-F12: while typing, the subject block and Close button step aside
  /// so the conversation keeps its room.
  final bool keyboardOpen;
  final ValueChanged<ScrollMetrics>? onListMetricsChanged;
  final List<SupportMessage> liveMessages;
  final bool staffTyping;

  /// FR-G04: e.g. "Triptel AI is typing" while the AI's reply is due;
  /// null shows the default "Support is typing".
  final String? typingLabel;
  final ScrollController scrollController;
  final TextEditingController replyController;
  final List<String> attachmentPaths;
  final ShareSelection? pendingShare;
  final bool sending;
  final bool closing;
  final String? error;
  final VoidCallback onAddAttachment;
  final void Function(int) onRemoveAttachment;
  final VoidCallback onPickShare;
  final VoidCallback onClearShare;
  final VoidCallback onReply;

  /// FR-C908: `null` in guest mode (no close endpoint exists) -- the
  /// Close button is omitted rather than shown disabled or error-prone.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final chip = ticketStatusChip(ticket.status);
    // `liveMessages` carries anything the socket delivered that a REST
    // fetch hasn't caught up with yet (including this device's own
    // just-sent message, which the ticket channel echoes back -- API.md
    // section 12); dedupe by id once the REST list catches up with it.
    final restMessages = ticket.messages ?? const <SupportMessage>[];
    final restIds = restMessages.map((m) => m.id).toSet();
    final messages = [
      ...restMessages,
      ...liveMessages.where((m) => !restIds.contains(m.id)),
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final isClosed = ticket.status == 'CLOSED';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // One always-present slot (collapsed while typing): adding or
        // removing Column children would make Flutter rebuild the message
        // list below, which re-attaches at offset 0 -- the oldest message.
        AnimatedSize(
          duration: const Duration(milliseconds: 150),
          alignment: Alignment.topCenter,
          child: keyboardOpen
              ? const SizedBox(width: double.infinity)
              : Column(
                  key: const ValueKey('ticket-subject-header'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(ticket.subject,
                                style: AppTypography.title()),
                          ),
                          StatusChip(label: chip.label, tone: chip.tone),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(ticket.reference,
                          style:
                              AppTypography.caption(color: AppColors.inkMuted)),
                    ),
                  ],
                ),
        ),
        if (aiEnabled == false) ...[
          const SizedBox(height: 12),
          const HumanModeBanner(),
        ],
        if (ticket.status == 'RESOLVED') ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('ticket-resolved-banner'),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppRadius.smallTag),
            ),
            child: Text(
              'This ticket has been resolved. Reply if you still need help.',
              style: AppTypography.body(color: AppColors.success),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Expanded(
          // Keyed so a sibling appearing/disappearing never rebuilds it.
          key: const ValueKey('ticket-thread-list-slot'),
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) {
              onListMetricsChanged?.call(n.metrics);
              return false;
            },
            child: ListView.builder(
              key: const ValueKey('ticket-thread-messages'),
              controller: scrollController,
              itemCount: messages.length,
              itemBuilder: (context, i) => _MessageBubble(message: messages[i]),
            ),
          ),
        ),
        if (staffTyping)
          Padding(
            key: const ValueKey('ticket-staff-typing'),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(typingLabel ?? 'Support is typing',
                    style: AppTypography.caption(color: AppColors.inkMuted)),
                const SizedBox(width: 4),
                const _TypingDots(),
              ],
            ),
          ),
        if (error != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(error!,
                style: AppTypography.caption(color: AppColors.danger)),
          ),
          const SizedBox(height: 8),
        ],
        if (isClosed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'This ticket is closed. It can no longer be replied to.',
              key: const ValueKey('ticket-closed-notice'),
              style: AppTypography.caption(color: AppColors.inkMuted),
            ),
          )
        else ...[
          for (var i = 0; i < attachmentPaths.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(attachmentPaths[i].split('/').last,
                        style: AppTypography.caption()),
                  ),
                  IconButton(
                    key: ValueKey('ticket-reply-remove-attachment-$i'),
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => onRemoveAttachment(i),
                  ),
                ],
              ),
            ),
          if (pendingShare != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      key: const ValueKey('ticket-pending-share-label'),
                      switch (pendingShare!) {
                        ShareOrderSelection(:final esim) =>
                          'Sharing order: ${esim.productTitle}',
                        ShareProductSelection(:final package) =>
                          'Sharing package: ${package.title}',
                      },
                      style: AppTypography.caption(),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('ticket-reply-remove-share'),
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: onClearShare,
                  ),
                ],
              ),
            ),
          ChatComposer(
            controller: replyController,
            hintText: 'Message',
            sending: sending,
            onSend: onReply,
            onAddAttachment: attachmentPaths.length < _maxAttachments
                ? onAddAttachment
                : null,
            showShare: true,
            onShare: pendingShare == null ? onPickShare : null,
          ),
          if (onClose != null && !keyboardOpen) ...[
            const SizedBox(height: 8),
            PillButton(
              key: const ValueKey('ticket-close-button'),
              label: closing ? 'Closing...' : 'Close ticket',
              variant: PillButtonVariant.secondary,
              onPressed: closing ? null : onClose,
            ),
          ],
        ],
        const SizedBox(height: 12),
      ],
    );
  }
}

/// FR-C902: a small bounce-dot "typing" indicator, matching web's
/// (never persisted -- API.md section 12).
class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: Opacity(
                  opacity: 0.3 +
                      0.7 *
                          (((_controller.value * 3 - i) % 3).clamp(0, 1) < 0.5
                              ? 1
                              : 0.2),
                  child: const Icon(Icons.circle,
                      size: 5, color: AppColors.inkMuted),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MessageBubble extends ConsumerWidget {
  const _MessageBubble({required this.message});

  final SupportMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // FR-C906: an AI message has is_staff: false (API.md section 12) but
    // still renders on the support side, same as a staff reply -- never
    // use isStaff alone to decide which side/icon/bubble colour to use.
    final isAi = message.senderType == 'AI';
    final isSupportSide = message.isStaff || isAi;
    final align =
        isSupportSide ? CrossAxisAlignment.start : CrossAxisAlignment.end;
    final fallbackIcon = Container(
      width: 28,
      height: 28,
      decoration: const BoxDecoration(
          color: AppColors.lilac100, shape: BoxShape.circle),
      child: Icon(
        isAi
            ? Icons.smart_toy_outlined
            : (message.isStaff ? Icons.support_agent : Icons.person),
        size: 16,
        color: AppColors.primary,
      ),
    );
    // FR-C906: card-only AI messages carry this literal body -- never
    // shown as text (same rule the web uses, API.md section 12).
    final showBody =
        message.body.isNotEmpty && message.body != '(attachment only)';
    // Same pattern as `FlagAvatar` -- a broken/unreachable avatar URL
    // falls back to the icon rather than surfacing a raw image error.
    final avatar = KeyedSubtree(
      key: const ValueKey('ticket-message-avatar'),
      child: message.authorAvatarUrl == null
          ? fallbackIcon
          : ClipOval(
              child: CachedNetworkImage(
                imageUrl: message.authorAvatarUrl!,
                width: 28,
                height: 28,
                fit: BoxFit.cover,
                placeholder: (_, __) => fallbackIcon,
                errorWidget: (_, __, ___) => fallbackIcon,
              ),
            ),
    );
    final time =
        DateFormat.yMMMd().add_jm().format(message.createdAt.toLocal());
    // FR-R21 (p23): customer bubbles filled primary on the right, support
    // and AI light on the left, the time inside the bubble.
    final bubble = Container(
      key: ValueKey('ticket-message-bubble-${message.id}'),
      constraints:
          BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: BoxDecoration(
        color: isSupportSide
            ? (isAi ? AppColors.aiBubble : AppColors.surface)
            : AppColors.primary,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isSupportSide ? 4 : 18),
          bottomRight: Radius.circular(isSupportSide ? 18 : 4),
        ),
        boxShadow: isSupportSide ? const [appCardShadow] : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(message.body,
                style: AppTypography.body(
                    color: isSupportSide ? AppColors.ink : AppColors.surface)),
          ),
          const SizedBox(height: 4),
          Text(
            time,
            key: ValueKey('ticket-message-time-${message.id}'),
            style: AppTypography.caption(
                color: isSupportSide
                    ? AppColors.inkMuted
                    : AppColors.surface.withValues(alpha: 0.85)),
          ),
        ],
      ),
    );
    return Padding(
      key: ValueKey('ticket-message-${message.id}'),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Column(
        crossAxisAlignment: align,
        children: [
          // The customer's own side needs no name; the support side says
          // who answered (staff name / "AI Assistant" + its AI badge).
          if (isSupportSide) ...[
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                avatar,
                const SizedBox(width: 6),
                Text(message.author,
                    style: AppTypography.caption(color: AppColors.inkMuted)),
                if (isAi) ...[
                  const SizedBox(width: 6),
                  const StatusChip(
                    key: ValueKey('ticket-message-ai-badge'),
                    label: 'AI',
                    tone: StatusTone.info,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
          ],
          if (showBody) bubble,
          if (message.messageType == 'ORDER_SHARE')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _SharedOrderCard(
                key: ValueKey('ticket-shared-order-${message.id}'),
                sharedOrder: message.sharedOrder,
              ),
            ),
          if (message.messageType == 'PRODUCT_SHARE')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _SharedProductCard(
                key: ValueKey('ticket-shared-product-${message.id}'),
                sharedProduct: message.sharedProduct,
              ),
            ),
          if (message.messageType == 'PRODUCT_LIST')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _ProductListCards(
                key: ValueKey('ticket-product-list-${message.id}'),
                products: message.sharedProducts,
              ),
            ),
          for (final attachment in message.attachments)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: InkWell(
                key: ValueKey('ticket-attachment-${attachment.id}'),
                onTap: () =>
                    ref.read(supportAttachmentOpenerProvider)(attachment),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.attach_file, size: 16),
                    const SizedBox(width: 4),
                    Text(attachment.name, style: AppTypography.caption()),
                  ],
                ),
              ),
            ),
          // Card/attachment-only messages have no bubble to hold the time.
          if (!showBody) ...[
            const SizedBox(height: 2),
            Text(time,
                key: ValueKey('ticket-message-time-${message.id}'),
                style: AppTypography.caption(color: AppColors.inkMuted)),
          ],
        ],
      ),
    );
  }
}

/// FR-C903: an `ORDER_SHARE` message's rich card. [sharedOrder] is `null`
/// when the shared order was since deleted (API.md section 12,
/// `ON DELETE SET NULL`) -- still a readable message, just a placeholder
/// instead of a card.
class _SharedOrderCard extends ConsumerWidget {
  const _SharedOrderCard({super.key, required this.sharedOrder});

  final SharedOrder? sharedOrder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = sharedOrder;
    if (order == null) {
      return _DeletedShareNotice(
          label: 'This shared order is no longer available.');
    }
    final rateAsync = ref.watch(selectedCurrencyRateProvider);
    final currencyAsync = ref.watch(currencyPreferenceProvider);
    final priceText = switch ((rateAsync, currencyAsync)) {
      (AsyncData(value: final rate), AsyncData(value: final code)) =>
        formatMoney(order.totalAmount, currencyCode: code, rateToBase: rate),
      _ => '',
    };
    // Only navigable once the order has provisioned a real eSIM profile
    // (API.md section 12: `esim_profile_id` is null until then) -- the
    // eSIM detail screen needs that id, not the order id itself.
    final canOpen = order.esimProfileId != null;
    return InkWell(
      key: const ValueKey('ticket-shared-order-tap'),
      borderRadius: BorderRadius.circular(AppRadius.smallTag),
      onTap: canOpen
          ? () => context.push('/my-esims/${order.esimProfileId}')
          : null,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.smallTag),
          border: Border.all(color: AppColors.lilac200),
        ),
        child: Row(
          children: [
            const Icon(Icons.receipt_long_outlined, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(order.productTitle, style: AppTypography.body()),
                  Text('${order.orderNo} · ${order.status}',
                      style: AppTypography.caption(color: AppColors.inkMuted)),
                ],
              ),
            ),
            if (priceText.isNotEmpty)
              Text(priceText, style: AppTypography.body()),
            if (canOpen)
              const Icon(Icons.chevron_right, color: AppColors.inkMuted),
          ],
        ),
      ),
    );
  }
}

/// FR-C903: a `PRODUCT_SHARE` message's rich card. [sharedProduct] is
/// `null` when the shared product was since deleted (same reasoning as
/// [_SharedOrderCard]).
class _SharedProductCard extends StatelessWidget {
  const _SharedProductCard({super.key, required this.sharedProduct});

  final SharedProduct? sharedProduct;

  @override
  Widget build(BuildContext context) {
    final product = sharedProduct;
    if (product == null) {
      return _DeletedShareNotice(
          label: 'This shared package is no longer available.');
    }
    return _ProductCard(
      key: const ValueKey('ticket-shared-product-tap'),
      product: product,
    );
  }
}

/// FR-C907: up to 20 package cards inside one AI `PRODUCT_LIST` message --
/// the first 5, then a "Show all N" / "Show fewer" toggle (same cap the
/// web folds behind, API.md section 12).
class _ProductListCards extends StatefulWidget {
  const _ProductListCards({super.key, required this.products});

  final List<SharedProduct> products;

  @override
  State<_ProductListCards> createState() => _ProductListCardsState();
}

class _ProductListCardsState extends State<_ProductListCards> {
  static const _collapsedCount = 5;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final products = widget.products;
    final showToggle = products.length > _collapsedCount;
    final visible =
        _expanded ? products : products.take(_collapsedCount).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final product in visible)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _ProductCard(
              key: ValueKey('ticket-product-list-card-${product.id}'),
              product: product,
            ),
          ),
        if (showToggle)
          TextButton(
            key: const ValueKey('ticket-product-list-toggle'),
            onPressed: () => setState(() => _expanded = !_expanded),
            child: Text(
              _expanded ? 'Show fewer' : 'Show all ${products.length}',
              style: AppTypography.caption(color: AppColors.primary),
            ),
          ),
      ],
    );
  }
}

/// A single package card -- used both for FR-C903's `PRODUCT_SHARE` share
/// and FR-C907's `PRODUCT_LIST` cards. Tapping the card (outside the Buy
/// Now button) opens the destination's plans screen, same as before;
/// **Buy now** re-fetches the real, current product (price/availability
/// may have changed since the card was posted) and goes straight to
/// checkout, exactly as `DestinationPlansScreen._goToCheckout` does.
class _ProductCard extends ConsumerStatefulWidget {
  const _ProductCard({super.key, required this.product});

  final SharedProduct product;

  @override
  ConsumerState<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends ConsumerState<_ProductCard> {
  bool _buying = false;

  Future<void> _buyNow() async {
    if (_buying) return;
    setState(() => _buying = true);
    final product = widget.product;
    try {
      final fullProduct =
          await ref.read(catalogApiProvider).getProduct(product.id);
      if (!mounted) return;
      context.push(
        '/checkout/review',
        extra: CheckoutReviewArgs(
          product: fullProduct,
          countryName: product.countryName ?? fullProduct.titleEn,
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _buying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final rateAsync = ref.watch(selectedCurrencyRateProvider);
    final currencyAsync = ref.watch(currencyPreferenceProvider);
    final priceText = switch ((rateAsync, currencyAsync)) {
      (AsyncData(value: final rate), AsyncData(value: final code)) =>
        formatMoney(product.retailPrice, currencyCode: code, rateToBase: rate),
      _ => '',
    };
    final dataLabel = product.isUnlimited
        ? 'Unlimited'
        : '${product.dataAmountGb.toStringAsFixed(product.dataAmountGb % 1 == 0 ? 0 : 1)} GB';
    // FR-R21 (p27): title, data · days, a big price and a filled Buy Now.
    // No "Recommended" badge -- the API doesn't mark one.
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: () => context.push('/explore/${product.countrySlug}'),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.lilac200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const TintedIcon(icon: Icons.sim_card_outlined, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(product.title, style: AppTypography.label()),
                        Text(
                            '$dataLabel · ${dayCountLabel(product.validityDays)}',
                            style: AppTypography.caption(
                                color: AppColors.inkMuted)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: AppColors.inkMuted),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(priceText,
                        key: ValueKey('ticket-product-price-${product.id}'),
                        style: AppTypography.headline()),
                  ),
                  SizedBox(
                    width: 128,
                    child: PillButton(
                      key: ValueKey('ticket-product-buy-now-${product.id}'),
                      label: 'Buy Now',
                      fullWidth: false,
                      onPressed: _buying ? null : _buyNow,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeletedShareNotice extends StatelessWidget {
  const _DeletedShareNotice({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.lilac100,
        borderRadius: BorderRadius.circular(AppRadius.smallTag),
      ),
      child:
          Text(label, style: AppTypography.caption(color: AppColors.inkMuted)),
    );
  }
}
