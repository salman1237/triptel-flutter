import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/platform_providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../compatibility/application/compatibility_providers.dart';
import '../../compatibility/application/home_esim_card.dart';

/// FR-G06: near the top of Home, whether this phone supports eSIM -- the
/// on-device verdict (FR-950, nothing sent anywhere). Supported: a green
/// tick and the device name. Not supported (Android): the Triptel eSIM
/// adapter offer (FR-G07). Couldn't confirm: opens the check. Information
/// only: it never blocks browsing or buying (Rules: Compatibility).
class HomeEsimSupportCard extends ConsumerWidget {
  const HomeEsimSupportCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final verdictAsync = ref.watch(esimVerdictProvider);
    final verdict = verdictAsync.valueOrNull;
    final kind = homeEsimCard(
      verdict,
      loading: verdictAsync.isLoading,
      isAndroid: ref.watch(isAndroidProvider),
    );
    final device = verdict?.deviceLabel ?? 'This phone';

    return switch (kind) {
      HomeEsimCard.hidden => const SizedBox.shrink(),
      HomeEsimCard.supported => _Card(
          key: const ValueKey('home-esim-supported'),
          icon: Icons.check_circle_rounded,
          accent: AppColors.success,
          title: 'Your phone supports eSIM',
          subtitle: device,
          onTap: () => context.push('/compatibility/result'),
        ),
      HomeEsimCard.notSupportedAdapter => _Card(
          key: const ValueKey('home-esim-not-supported'),
          icon: Icons.sim_card_alert_rounded,
          accent: AppColors.warning,
          title: "Your phone doesn't support eSIM",
          subtitle: 'Use Triptel with the Triptel eSIM adapter.',
          action: 'Get the adapter',
          onTap: () => context.push('/adapter-order'),
        ),
      HomeEsimCard.notSupported => _Card(
          key: const ValueKey('home-esim-not-supported'),
          icon: Icons.sim_card_alert_rounded,
          accent: AppColors.warning,
          title: "Your phone doesn't support eSIM",
          subtitle: "$device can't install an eSIM. See which phones can.",
          onTap: () => context.push('/compatibility/result'),
        ),
      HomeEsimCard.unknown => _Card(
          key: const ValueKey('home-esim-unknown'),
          icon: Icons.help_outline_rounded,
          accent: AppColors.sky,
          title: "We couldn't confirm eSIM support",
          subtitle: 'Check your phone in a few seconds.',
          action: 'Check',
          onTap: () => context.push('/compatibility'),
        ),
    };
  }
}

class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.action,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final String? action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.field),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.field),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.field),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                TintedIcon(icon: icon, accent: accent, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppTypography.label()),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style:
                              AppTypography.caption(color: AppColors.inkMuted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (action != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(action!,
                        style: AppTypography.caption(color: AppColors.surface)
                            .copyWith(fontWeight: FontWeight.w700)),
                  )
                else
                  const Icon(Icons.chevron_right_rounded,
                      color: AppColors.inkMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
