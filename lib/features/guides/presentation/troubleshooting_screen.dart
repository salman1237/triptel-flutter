import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../support/application/open_support_chat.dart';
import '../application/esim_setup_guide_content.dart';
import '../application/troubleshooting_content.dart';

({IconData icon, Color accent}) _visual(TroubleIssue issue) =>
    switch (issue.id) {
      'not-installing' => (
          icon: Icons.qr_code_2_rounded,
          accent: AppColors.warning
        ),
      'not-active-yet' => (
          icon: Icons.hourglass_top_rounded,
          accent: AppColors.sky
        ),
      'no-internet' => (
          icon: Icons.signal_cellular_connected_no_internet_4_bar_rounded,
          accent: AppColors.danger
        ),
      'not-working-abroad' => (
          icon: Icons.travel_explore_rounded,
          accent: AppColors.promo
        ),
      _ => (icon: Icons.data_usage_rounded, accent: AppColors.success),
    };

GuidePlatform _devicePlatform() =>
    Platform.isIOS ? GuidePlatform.ios : GuidePlatform.android;

/// FR-R18 (screenbook p19): quick fixes before contacting support. Chips
/// filter by [TroubleCategory]; each row opens [TroubleshootingIssueScreen].
class TroubleshootingScreen extends StatefulWidget {
  const TroubleshootingScreen({super.key, this.platform});

  /// Whose steps to show; defaults to this device's platform.
  final GuidePlatform? platform;

  @override
  State<TroubleshootingScreen> createState() => _TroubleshootingScreenState();
}

class _TroubleshootingScreenState extends State<TroubleshootingScreen> {
  /// Null = "All".
  TroubleCategory? _category;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final i
          in troubleshootingIssues(widget.platform ?? _devicePlatform()))
        if (_category == null || i.category == _category) i,
    ];
    return TriptelScaffold(
      key: const ValueKey('troubleshooting-screen'),
      scrollable: true,
      appBar: AppBar(
        centerTitle: true,
        title: Text('Troubleshooting', style: AppTypography.headline()),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Facing an issue? Try these quick fixes before contacting '
                  'support.',
                  style: AppTypography.body(color: AppColors.inkMuted),
                ),
              ),
              const SpotIllustration(
                icon: Icons.build_circle_outlined,
                accent: AppColors.success,
                size: 96,
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilterChips(
            key: const ValueKey('troubleshooting-filter'),
            options: [
              'All',
              for (final c in TroubleCategory.values) c.label,
            ],
            selectedIndex: _category == null
                ? 0
                : TroubleCategory.values.indexOf(_category!) + 1,
            onChanged: (i) => setState(() =>
                _category = i == 0 ? null : TroubleCategory.values[i - 1]),
          ),
          const SizedBox(height: 16),
          IconTileGroup(
            children: [
              for (final issue in shown)
                IconTileRow(
                  key: ValueKey('troubleshooting-issue-${issue.id}'),
                  icon: _visual(issue).icon,
                  accent: _visual(issue).accent,
                  title: issue.title,
                  subtitle: issue.subtitle,
                  onTap: () => context.push('/troubleshooting/${issue.id}'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.gutter),
        ],
      ),
    );
  }
}

/// One issue's fix steps, then the way out: the issue's own action (the
/// install guide or My eSIMs) and "Still stuck?" → the support chat.
class TroubleshootingIssueScreen extends ConsumerWidget {
  const TroubleshootingIssueScreen(
      {super.key, required this.issueId, this.platform});

  final String issueId;

  /// Whose steps to show; defaults to this device's platform.
  final GuidePlatform? platform;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final issue = troubleshootingIssue(issueId, platform ?? _devicePlatform());
    if (issue == null) {
      return TriptelScaffold(
        appBar: AppBar(),
        body: const Center(
          child: EmptyState(
            icon: Icons.help_outline,
            message: "We couldn't find that help topic.",
          ),
        ),
      );
    }
    final visual = _visual(issue);
    final opening = ref.watch(openingSupportChatProvider);

    return TriptelScaffold(
      key: ValueKey('troubleshooting-detail-${issue.id}'),
      scrollable: true,
      appBar: AppBar(
        centerTitle: true,
        title: Text(issue.category.label, style: AppTypography.headline()),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TintedIcon(icon: visual.icon, accent: visual.accent, size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(issue.title, style: AppTypography.title()),
                    Text(issue.subtitle,
                        style: AppTypography.body(color: AppColors.inkMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Try these steps', style: AppTypography.label()),
          const SizedBox(height: 8),
          Container(
            key: const ValueKey('troubleshooting-steps'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              boxShadow: const [appCardShadow],
            ),
            child: Column(
              children: [
                for (var i = 0; i < issue.steps.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                        bottom: i == issue.steps.length - 1 ? 0 : 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: AppColors.lilac100,
                          child: Text('${i + 1}',
                              style: AppTypography.caption(
                                  color: AppColors.primary)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child:
                              Text(issue.steps[i], style: AppTypography.body()),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (issue.action != null) ...[
            const SizedBox(height: 16),
            PillButton(
              key: const ValueKey('troubleshooting-action'),
              label: switch (issue.action!) {
                TroubleAction.installGuide => 'Open the install guide',
                TroubleAction.myEsims => 'Go to My eSIMs',
              },
              variant: PillButtonVariant.secondary,
              onPressed: () {
                if (issue.action == TroubleAction.installGuide) {
                  context.push('/guides/install');
                } else {
                  context.go('/my-esims');
                }
              },
            ),
          ],
          const SizedBox(height: 24),
          InfoBox(
            icon: Icons.support_agent_rounded,
            // FR-901's own line ("Still stuck? Contact Support with your
            // order number."), now with a working chat button below it.
            text: setupGuideTroubleshooting[4],
          ),
          const SizedBox(height: 12),
          PillButton(
            key: const ValueKey('troubleshooting-chat'),
            label: 'Chat with Support',
            onPressed: opening ? null : () => openSupportChat(context, ref),
          ),
          const SizedBox(height: AppSpacing.gutter),
        ],
      ),
    );
  }
}
