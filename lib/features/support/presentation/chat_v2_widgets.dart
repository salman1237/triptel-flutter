import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';

/// FR-R20 / FR-R21: the request for a person. The backend's AI guardrail
/// hands off when the customer asks for one (`ai_svc.py` HAND OFF rules,
/// then `ai_enabled` goes false) -- the app only ever sends this text, it
/// never fakes a "connected to an agent" state.
const humanHandoverMessage = "I'd like to talk to a human agent.";

/// FR-R21 (screenbook p26): the AI welcome's quick replies -- each is sent
/// as the customer's first message, verbatim. All are topics the backend
/// assistant handles or hands off (packages, install/activate, usage,
/// connection, refunds -> human).
const aiQuickReplies = [
  (icon: Icons.shopping_bag_outlined, text: 'Choose a data package'),
  (icon: Icons.qr_code_2_rounded, text: 'Install my eSIM'),
  (icon: Icons.check_circle_outline, text: 'Activate my eSIM'),
  (icon: Icons.signal_cellular_alt_rounded, text: 'Check my data balance'),
  (icon: Icons.wifi_rounded, text: "I'm having a connection issue"),
  (icon: Icons.currency_exchange_rounded, text: 'Refund or cancellation'),
];

/// FR-R21 (p23/p26): the chat app bar's title -- avatar, "Triptel Support",
/// and the real mode: "AI Assistant • Online" while `ai_enabled`, "Human
/// Support" once a person has taken over; nothing when unknown.
class ChatHeaderTitle extends StatelessWidget {
  const ChatHeaderTitle({super.key, required this.aiEnabled});

  final bool? aiEnabled;

  @override
  Widget build(BuildContext context) {
    final human = aiEnabled == false;
    return Row(
      key: const ValueKey('chat-header'),
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: AppColors.lilac100,
              child: Icon(
                human ? Icons.support_agent_rounded : Icons.smart_toy_outlined,
                color: AppColors.primary,
                size: 22,
              ),
            ),
            if (aiEnabled == true)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: AppColors.success,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.surface, width: 2),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Triptel Support', style: AppTypography.label()),
              if (aiEnabled != null)
                Text(
                  human ? 'Human Support' : 'AI Assistant • Online',
                  key: const ValueKey('chat-header-mode'),
                  style: AppTypography.caption(
                      color: human ? AppColors.inkMuted : AppColors.successInk),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// FR-R21: shown once `ai_enabled` is false (a person has the chat).
class HumanModeBanner extends StatelessWidget {
  const HumanModeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('chat-human-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.sky.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.smallTag),
      ),
      child: Row(
        children: [
          const Icon(Icons.support_agent_rounded,
              size: 18, color: AppColors.skyInk),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              "You're now chatting with a real support agent.",
              style: AppTypography.caption(color: AppColors.skyInk),
            ),
          ),
        ],
      ),
    );
  }
}

/// FR-R21 (p26): the compose-first state as the AI welcome. Tapping a
/// quick reply sends its text as the first message ([onQuickReply]).
class AiWelcome extends StatelessWidget {
  const AiWelcome({super.key, required this.onQuickReply, this.enabled = true});

  final ValueChanged<String> onQuickReply;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('new-chat-placeholder'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        const Center(
          child: SpotIllustration(
            icon: Icons.smart_toy_outlined,
            secondaryIcon: Icons.flight_takeoff_rounded,
            size: 120,
          ),
        ),
        const SizedBox(height: 8),
        Text("Hi! I'm Triptel AI 👋",
            textAlign: TextAlign.center, style: AppTypography.title()),
        const SizedBox(height: 6),
        Text(
          'Your travel connectivity assistant. I can help with eSIM '
          'packages, installation, activation, data usage and '
          'troubleshooting, and bring in our team when you need a person.',
          textAlign: TextAlign.center,
          style: AppTypography.body(color: AppColors.inkMuted),
        ),
        const SizedBox(height: 16),
        Text('How can I help you today?', style: AppTypography.label()),
        const SizedBox(height: 8),
        IconTileGroup(
          children: [
            for (var i = 0; i < aiQuickReplies.length; i++)
              IconTileRow(
                key: ValueKey('chat-quick-reply-$i'),
                icon: aiQuickReplies[i].icon,
                title: aiQuickReplies[i].text,
                onTap:
                    enabled ? () => onQuickReply(aiQuickReplies[i].text) : null,
              ),
          ],
        ),
      ],
    );
  }
}

/// FR-R21 (p30): confirm before asking for a person. True = send
/// [humanHandoverMessage]. Only real promises: no response-time claim.
Future<bool> showHumanHandoverDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => Dialog(
      key: const ValueKey('chat-handover-dialog'),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ),
            const Center(
              child: SpotIllustration(
                icon: Icons.support_agent_rounded,
                accent: AppColors.primary,
                secondaryIcon: Icons.check_circle_rounded,
                size: 110,
              ),
            ),
            const SizedBox(height: 8),
            Text('Chat with a Human Agent?',
                textAlign: TextAlign.center, style: AppTypography.headline()),
            const SizedBox(height: 8),
            Text(
              'I can keep trying to help, or ask our team to take over this '
              'chat.',
              textAlign: TextAlign.center,
              style: AppTypography.body(color: AppColors.inkMuted),
            ),
            const SizedBox(height: 12),
            for (final line in const [
              (Icons.person_outline, 'A real Triptel support specialist'),
              (
                Icons.chat_bubble_outline,
                'Same chat, full conversation history'
              ),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(line.$1, size: 18, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(line.$2, style: AppTypography.caption())),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            PillButton(
              key: const ValueKey('chat-handover-connect'),
              label: 'Connect to Human Agent',
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 8),
            PillButton(
              key: const ValueKey('chat-handover-continue-ai'),
              label: 'Continue with AI',
              variant: PillButtonVariant.secondary,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    ),
  );
  return result ?? false;
}

/// FR-R21 (p23): + attach (round), rounded field (share inside), round send.
/// Keeps FR-1103/C903's `ticket-reply-*` keys.
class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.hintText,
    required this.sending,
    required this.onSend,
    this.onAddAttachment,
    this.onShare,
    this.showShare = false,
  });

  final TextEditingController controller;
  final String hintText;
  final bool sending;
  final VoidCallback onSend;

  /// Null hides the attach button (the attachment limit is reached).
  final VoidCallback? onAddAttachment;

  /// Null with [showShare] = disabled (a share is already pending).
  final VoidCallback? onShare;
  final bool showShare;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (onAddAttachment != null)
          IconButton.outlined(
            key: const ValueKey('ticket-reply-add-attachment-button'),
            tooltip: 'Attach a photo',
            icon: const Icon(Icons.add, color: AppColors.ink),
            style: IconButton.styleFrom(
                side: const BorderSide(color: AppColors.line),
                backgroundColor: AppColors.surface),
            onPressed: onAddAttachment,
          ),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            key: const ValueKey('ticket-reply-field'),
            controller: controller,
            minLines: 1,
            maxLines: 4,
            // Rounded rect (card radius), not a 999 pill: a pill turns into an oval once
            // the text wraps. Share sits inside the field so the text gets
            // the width (a device at a large font squeezed it to ~45 %).
            decoration: InputDecoration(
              hintText: hintText,
              filled: true,
              fillColor: AppColors.surface,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              suffixIcon: showShare
                  ? IconButton(
                      key: const ValueKey('ticket-reply-share-button'),
                      tooltip: 'Share an order or package',
                      icon: const Icon(Icons.share_outlined),
                      onPressed: onShare,
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
                borderSide: const BorderSide(color: AppColors.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
                borderSide: const BorderSide(color: AppColors.line),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        IconButton.filled(
          key: const ValueKey('ticket-reply-send-button'),
          tooltip: 'Send',
          style: IconButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.surface),
          icon: sending
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppColors.surface),
                )
              : const Icon(Icons.arrow_forward_rounded),
          onPressed: sending ? null : onSend,
        ),
      ],
    );
  }
}
