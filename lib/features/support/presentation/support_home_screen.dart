import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/auth_state.dart';
import '../../compatibility/presentation/compatibility_promo_card.dart';
import '../../tracking/presentation/track_esim_dialog.dart';
import '../application/open_support_chat.dart';
import 'contact_shortcuts_sheet.dart';

/// FR-R03: the Support tab (screenbook p15/p25). Hosts "Chat with Support"
/// (guest or signed-in), FR-953's compatibility check card (moved here
/// from Home by FR-R05) and the help rows that used to sit in Account.
/// FR-R17 layers the screenbook's hero, search and topic tiles on top.
class SupportHomeScreen extends ConsumerWidget {
  const SupportHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(authNotifierProvider).value is AuthAuthenticated;
    final opening = ref.watch(openingSupportChatProvider);

    return TriptelScaffold(
      key: const ValueKey('support-tab'),
      scrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.gutter),
          Text('Support', style: AppTypography.title()),
          const SizedBox(height: 4),
          Text(
            'Get quick help, setup guides and support for your Triptel eSIM.',
            style: AppTypography.body(color: AppColors.inkMuted),
          ),
          const SizedBox(height: 20),
          PillButton(
            key: const ValueKey('support-chat-button'),
            label: 'Chat with Support',
            onPressed: opening ? null : () => openSupportChat(context, ref),
          ),
          const SizedBox(height: 16),
          const CompatibilityPromoCard(),
          const SizedBox(height: 16),
          IconTileGroup(
            children: [
              if (signedIn)
                IconTileRow(
                  key: const ValueKey('support-conversations-row'),
                  icon: Icons.forum_outlined,
                  title: 'My conversations',
                  onTap: () => context.push('/support'),
                ),
              IconTileRow(
                key: const ValueKey('support-compatibility-row'),
                icon: Icons.phone_iphone_outlined,
                accent: AppColors.sky,
                title: 'Supported devices',
                onTap: () => context.push('/compatibility/devices'),
              ),
              IconTileRow(
                key: const ValueKey('support-setup-guide-row'),
                icon: Icons.menu_book_outlined,
                accent: AppColors.success,
                title: 'Setup guide',
                onTap: () => context.push('/guides/esim-setup-guide'),
              ),
              IconTileRow(
                key: const ValueKey('support-contact-row'),
                icon: Icons.contact_support_outlined,
                accent: AppColors.warning,
                title: 'Contact us',
                onTap: () => showContactShortcutsSheet(context),
              ),
              IconTileRow(
                key: const ValueKey('support-track-row'),
                icon: Icons.location_searching,
                accent: AppColors.promo,
                title: 'Track an eSIM',
                onTap: () => showTrackEsimDialog(context),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.gutter),
        ],
      ),
    );
  }
}
