import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/install/url_launcher_provider.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../bootstrap/application/bootstrap_providers.dart';
import '../../bootstrap/data/models/public_settings.dart';
import '../application/contact_shortcuts.dart';
import '../application/open_support_chat.dart';

/// What the agent card puts in the chat's message box. The backend's AI
/// guardrail hands off to a person when the customer asks for one
/// (`ai_svc.py` HAND OFF rules) -- the customer sends it, nothing is faked.
const askForAgentDraft = "I'd like to talk to a human agent.";

/// FR-R20 (screenbook p22): Contact Support. Two chat options (the AI
/// assistant, or the same chat asking for a person) and "Other ways to
/// reach us" -- FR-1104's real `GET /settings/public` contacts, each hidden
/// when null.
class ContactSupportScreen extends ConsumerWidget {
  const ContactSupportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opening = ref.watch(openingSupportChatProvider);
    final bootstrapAsync = ref.watch(bootstrapProvider);

    return TriptelScaffold(
      key: const ValueKey('contact-support-screen'),
      scrollable: true,
      appBar: AppBar(
        centerTitle: true,
        title: Text('Contact Support', style: AppTypography.headline()),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Still need help? Choose the best way to get support from our '
            'team.',
            style: AppTypography.body(color: AppColors.inkMuted),
          ),
          const SizedBox(height: 16),
          _ChatOptionCard(
            key: const ValueKey('contact-ai-card'),
            icon: Icons.smart_toy_outlined,
            accent: AppColors.primary,
            title: 'Chat with AI Assistant',
            chip: 'Instant · 24/7',
            chipTone: StatusTone.success,
            body: 'Quick answers about installing, activating and your '
                'orders.',
            onTap: opening ? null : () => openSupportChat(context, ref),
          ),
          const SizedBox(height: 12),
          _ChatOptionCard(
            key: const ValueKey('contact-agent-card'),
            icon: Icons.support_agent_rounded,
            accent: AppColors.warning,
            title: 'Chat with a Support Agent',
            chip: 'Human support',
            chipTone: StatusTone.info,
            body: 'Opens the chat with a request for a real person, ready '
                'to send.',
            onTap: opening
                ? null
                : () => openSupportChat(context, ref, draft: askForAgentDraft),
          ),
          const SizedBox(height: 24),
          Text('Other ways to reach us', style: AppTypography.headline()),
          const SizedBox(height: 12),
          switch (bootstrapAsync) {
            AsyncData(:final value) =>
              ContactShortcutRows(settings: value.settings),
            AsyncError() => Text(
                "We couldn't load contact details.",
                style: AppTypography.body(color: AppColors.inkMuted),
              ),
            _ => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
          },
          const SizedBox(height: AppSpacing.gutter),
        ],
      ),
    );
  }
}

class _ChatOptionCard extends StatelessWidget {
  const _ChatOptionCard({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    required this.chip,
    required this.chipTone,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String chip;
  final StatusTone chipTone;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: const [appCardShadow],
      ),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                TintedIcon(icon: icon, accent: accent, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppTypography.label()),
                      const SizedBox(height: 6),
                      StatusChip(label: chip, tone: chipTone),
                      const SizedBox(height: 6),
                      Text(body,
                          style:
                              AppTypography.caption(color: AppColors.inkMuted)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.inkMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// FR-1104: WhatsApp / phone / email from `GET /settings/public` (API.md
/// section 1) -- each row only shows when its field is real and non-null,
/// never invented or hidden-as-a-whole for one missing field.
class ContactShortcutRows extends ConsumerWidget {
  const ContactShortcutRows({super.key, required this.settings});

  final PublicSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final whatsapp = settings.supportWhatsapp;
    final phone = settings.supportPhone;
    final email = settings.supportEmail;
    final launch = ref.read(urlLauncherProvider);

    if (whatsapp == null && phone == null && email == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: EmptyState(
          icon: Icons.support_agent_outlined,
          message: 'No contact details are available right now.',
        ),
      );
    }

    return IconTileGroup(
      children: [
        if (email != null)
          IconTileRow(
            key: const ValueKey('contact-email-row'),
            icon: Icons.email_outlined,
            title: 'Email Support',
            subtitle: email,
            onTap: () => launch(contactEmailUri(email)),
          ),
        if (whatsapp != null)
          IconTileRow(
            key: const ValueKey('contact-whatsapp-row'),
            icon: Icons.chat_bubble_outline,
            accent: AppColors.success,
            title: 'WhatsApp',
            subtitle: whatsapp,
            onTap: () => launch(contactWhatsappUri(whatsapp)),
          ),
        if (phone != null)
          IconTileRow(
            key: const ValueKey('contact-phone-row'),
            icon: Icons.call_outlined,
            accent: AppColors.sky,
            title: 'Call us',
            subtitle: phone,
            onTap: () => launch(contactPhoneUri(phone)),
          ),
      ],
    );
  }
}
