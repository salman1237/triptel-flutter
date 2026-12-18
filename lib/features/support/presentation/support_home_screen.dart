import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/auth_state.dart';
import '../../tracking/presentation/track_esim_dialog.dart';
import '../application/open_support_chat.dart';
import '../application/support_topics.dart';
import '../../guides/presentation/video_tutorials_section.dart';
import 'contact_buttons.dart';

/// FR-R03 / FR-R17: the Support tab (screenbook p25 / p15).
///
/// Hero ("We're here 24/7" -- Triptel's own published claim, web
/// `locales/en.json` "24/7 Support"), "Chat with Support" (FR-C904 /
/// FR-C908 routing, guest included), a help search that filters the topic
/// tiles, the tiles themselves, and the "Ask our AI Support Agent" card,
/// which opens the same chat (the backend's AI assistant answers there).
/// Troubleshoot (FR-R18) opens /troubleshooting; FAQs join with FR-R23.
class SupportHomeScreen extends ConsumerStatefulWidget {
  const SupportHomeScreen({super.key});

  @override
  ConsumerState<SupportHomeScreen> createState() => _SupportHomeScreenState();
}

class _SupportHomeScreenState extends ConsumerState<SupportHomeScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ({IconData icon, Color accent, VoidCallback onTap}) _visual(SupportTopic t) =>
      switch (t) {
        SupportTopic.install => (
            icon: Icons.qr_code_2_rounded,
            accent: AppColors.primary,
            onTap: () => context.push('/guides/install'),
          ),
        SupportTopic.troubleshoot => (
            icon: Icons.build_circle_outlined,
            accent: AppColors.danger,
            onTap: () => context.push('/troubleshooting'),
          ),
        // FR-R23: the staff-written FAQ (GET /support/faq).
        SupportTopic.faq => (
            icon: Icons.quiz_outlined,
            accent: AppColors.sky,
            onTap: () => context.push('/support/faq'),
          ),
        SupportTopic.compatibility => (
            icon: Icons.phone_iphone_outlined,
            accent: AppColors.sky,
            onTap: () => context.push('/compatibility'),
          ),
        SupportTopic.checkData => (
            icon: Icons.data_usage_rounded,
            accent: AppColors.success,
            onTap: () => context.go('/my-esims'),
          ),
        SupportTopic.conversations => (
            icon: Icons.forum_outlined,
            accent: AppColors.primary,
            onTap: () => context.push('/support'),
          ),
        SupportTopic.track => (
            icon: Icons.location_searching,
            accent: AppColors.promo,
            onTap: () => showTrackEsimDialog(context),
          ),
      };

  @override
  Widget build(BuildContext context) {
    // valueOrNull: an auth error (network down at launch) reads as signed
    // out, never a crash (AuthNotifier's own contract).
    final signedIn =
        ref.watch(authNotifierProvider).valueOrNull is AuthAuthenticated;
    final opening = ref.watch(openingSupportChatProvider);
    void openChat() => openSupportChat(context, ref);

    final available = [
      for (final t in SupportTopic.values)
        // A guest has no ticket list to open (guest chats resume from the
        // Chat button itself, FR-C908).
        if (t != SupportTopic.conversations || signedIn) t,
    ];
    final topics = filterSupportTopics(_query, available);

    return TriptelScaffold(
      key: const ValueKey('support-tab'),
      scrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.gutter),
          const _Hero(),
          const SizedBox(height: 16),
          PillButton(
            key: const ValueKey('support-chat-button'),
            label: 'Chat with Support',
            onPressed: opening ? null : openChat,
          ),
          // FR-G05: reach the team directly, right under the chat.
          const SizedBox(height: 12),
          const ContactButtonsRow(),
          const SizedBox(height: 16),
          Semantics(
            label: 'Search help topics',
            child: SearchPill(
              key: const ValueKey('support-search'),
              hintText: 'Search for help',
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const SizedBox(height: 16),
          if (topics.isEmpty)
            Padding(
              key: const ValueKey('support-no-topics'),
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No help topics match "${_query.trim()}". Ask us in the '
                'chat instead.',
                textAlign: TextAlign.center,
                style: AppTypography.body(color: AppColors.inkMuted),
              ),
            )
          else
            // Two columns (p25) of rows sized to their tallest tile: a
            // fixed 3-column grid clipped and split long labels on a phone.
            Column(
              key: const ValueKey('support-topics'),
              children: [
                for (var r = 0; r < topics.length; r += 2) ...[
                  if (r > 0) const SizedBox(height: 12),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var c = 0; c < 2; c++) ...[
                          if (c > 0) const SizedBox(width: 12),
                          Expanded(
                            child: r + c < topics.length
                                ? CategoryTile(
                                    key: ValueKey(
                                        'support-topic-${topics[r + c].name}'),
                                    icon: _visual(topics[r + c]).icon,
                                    accent: _visual(topics[r + c]).accent,
                                    label: topics[r + c].label,
                                    subtitle: topics[r + c].subtitle,
                                    stacked: true,
                                    onTap: _visual(topics[r + c]).onTap,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          // FR-G08: the client's how-to videos (they play offline).
          const SizedBox(height: 20),
          const VideoTutorialsSection(),
          const SizedBox(height: 16),
          GradientBanner(
            key: const ValueKey('support-ai-card'),
            title: 'Need quick assistance?',
            subtitle: 'Ask our AI Support Agent',
            icon: Icons.smart_toy_outlined,
            onTap: opening ? null : openChat,
          ),
          const SizedBox(height: AppSpacing.gutter),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('support-hero'),
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          // lilac50, not lilac100: inkMuted body text stays >= 4.5:1.
          colors: [AppColors.lilac50, AppColors.surface],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text("Need help?\nWe're here 24/7",
                    style: AppTypography.title()),
              ),
              const SpotIllustration(
                icon: Icons.support_agent_rounded,
                secondaryIcon: Icons.flight_takeoff_rounded,
                size: 96,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              'Get instant answers from our AI assistant or chat with our '
              'team.',
              style: AppTypography.body(color: AppColors.inkMuted),
            ),
          ),
        ],
      ),
    );
  }
}
