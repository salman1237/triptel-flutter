import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';

/// FR-R19 (screenbook p20): the Device compatibility entry. "Check My
/// Device" runs FR-950's on-device check (FR-951's result screen);
/// "Browse Compatible Devices" opens FR-952's list. p20's "Use a Triptel
/// eSIM Adapter" row is omitted: adapter features are rested (user,
/// 2026-12-07).
class CompatibilityIntroScreen extends StatelessWidget {
  const CompatibilityIntroScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return TriptelScaffold(
      key: const ValueKey('compatibility-intro-screen'),
      scrollable: true,
      appBar: AppBar(
        centerTitle: true,
        title: Text('Device Compatibility', style: AppTypography.headline()),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          const Center(
            child: SpotIllustration(
              icon: Icons.phone_iphone_rounded,
              accent: AppColors.primary,
              secondaryIcon: Icons.check_circle_rounded,
            ),
          ),
          const SizedBox(height: 16),
          Text('Does your device support eSIM?',
              textAlign: TextAlign.center, style: AppTypography.title()),
          const SizedBox(height: 8),
          Text(
            'Check this phone instantly, or browse the compatible device '
            'list.',
            textAlign: TextAlign.center,
            style: AppTypography.body(color: AppColors.inkMuted),
          ),
          const SizedBox(height: 24),
          PillButton(
            key: const ValueKey('compatibility-check-button'),
            label: 'Check My Device',
            onPressed: () => context.push('/compatibility/result'),
          ),
          const SizedBox(height: 16),
          IconTileGroup(
            children: [
              IconTileRow(
                key: const ValueKey('compatibility-browse-row'),
                icon: Icons.phone_android_rounded,
                accent: AppColors.sky,
                title: 'Browse Compatible Devices',
                onTap: () => context.push('/compatibility/devices'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.gutter),
        ],
      ),
    );
  }
}
