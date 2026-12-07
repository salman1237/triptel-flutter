import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';

/// FR-F09 / FR-F10: what a signed-out customer sees on a tab that needs an
/// account (Wallet, My eSIMs) -- an illustration, what the account gives
/// them (real features only) and Create account / Sign in -- never a "We
/// couldn't load ..." error for what is simply a missing sign-in.
class GuestPrompt extends StatelessWidget {
  const GuestPrompt({
    super.key,
    required this.icon,
    required this.secondaryIcon,
    required this.title,
    required this.message,
    required this.benefits,
  });

  final IconData icon;
  final IconData secondaryIcon;
  final String title;
  final String message;
  final List<({IconData icon, Color accent, String text})> benefits;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter, 8, AppSpacing.gutter, AppSpacing.gutter),
      children: [
        Center(
          child: SpotIllustration(
            icon: icon,
            secondaryIcon: secondaryIcon,
            size: 150,
          ),
        ),
        const SizedBox(height: 12),
        Text(title,
            key: const ValueKey('guest-prompt-title'),
            textAlign: TextAlign.center,
            style: AppTypography.title()),
        const SizedBox(height: 8),
        Text(message,
            textAlign: TextAlign.center,
            style: AppTypography.body(color: AppColors.inkMuted)),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            boxShadow: const [appCardShadow],
          ),
          child: Column(
            children: [
              for (var i = 0; i < benefits.length; i++)
                Padding(
                  key: ValueKey('guest-benefit-$i'),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      TintedIcon(
                          icon: benefits[i].icon,
                          accent: benefits[i].accent,
                          size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(benefits[i].text,
                            style: AppTypography.label()),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        PillButton(
          key: const ValueKey('guest-create-account'),
          label: 'Create a free account',
          onPressed: () => context.push('/register'),
        ),
        const SizedBox(height: 12),
        PillButton(
          key: const ValueKey('guest-sign-in'),
          label: 'I already have an account',
          variant: PillButtonVariant.secondary,
          onPressed: () => context.push('/login'),
        ),
      ],
    );
  }
}
