import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/install/url_launcher_provider.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../bootstrap/application/bootstrap_providers.dart';
import '../application/contact_shortcuts.dart';

/// FR-G05 / FR-G07: WhatsApp, Call and Email buttons for the support team,
/// side by side, from `GET /settings/public` (`support_whatsapp` /
/// `support_phone` / `support_email`). A missing field hides its button;
/// with none at all the row is left out -- never an invented contact.
/// [whatsappText] / [emailSubject] prefill the message (the adapter order).
class ContactButtonsRow extends ConsumerWidget {
  const ContactButtonsRow({
    super.key,
    this.whatsappText,
    this.emailSubject,
    this.emailBody,
  });

  final String? whatsappText;
  final String? emailSubject;
  final String? emailBody;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(bootstrapProvider).valueOrNull?.settings;
    if (settings == null) return const SizedBox.shrink();
    final whatsapp = settings.supportWhatsapp;
    final phone = settings.supportPhone;
    final email = settings.supportEmail;
    final launch = ref.read(urlLauncherProvider);

    final buttons = <Widget>[
      if (whatsapp != null && whatsapp.trim().isNotEmpty)
        _ContactButton(
          key: const ValueKey('contact-button-whatsapp'),
          icon: Icons.chat_rounded,
          accent: AppColors.success,
          label: 'WhatsApp',
          semanticLabel: 'WhatsApp our support team',
          onTap: () => launch(contactWhatsappUri(whatsapp, text: whatsappText)),
        ),
      if (phone != null && phone.trim().isNotEmpty)
        _ContactButton(
          key: const ValueKey('contact-button-call'),
          icon: Icons.call_rounded,
          accent: AppColors.sky,
          label: 'Call',
          semanticLabel: 'Call our support team',
          onTap: () => launch(contactPhoneUri(phone)),
        ),
      if (email != null && email.trim().isNotEmpty)
        _ContactButton(
          key: const ValueKey('contact-button-email'),
          icon: Icons.mail_rounded,
          accent: AppColors.primary,
          label: 'Email',
          semanticLabel: 'Email our support team',
          onTap: () => launch(
              contactEmailUri(email, subject: emailSubject, body: emailBody)),
        ),
    ];
    if (buttons.isEmpty) return const SizedBox.shrink();

    return IntrinsicHeight(
      key: const ValueKey('contact-buttons'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: buttons[i]),
          ],
        ],
      ),
    );
  }
}

class _ContactButton extends StatelessWidget {
  const _ContactButton({
    super.key,
    required this.icon,
    required this.accent,
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String label;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      // excludeSemantics drops the InkWell's own action: re-expose it, or
      // TalkBack/VoiceOver can't press the button.
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.field),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.field),
          child: Container(
            constraints: const BoxConstraints(minHeight: 72),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.field),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TintedIcon(icon: icon, accent: accent, size: 36),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, maxLines: 1, style: AppTypography.label()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
