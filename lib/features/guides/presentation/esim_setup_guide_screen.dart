import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/esim_setup_guide_content.dart';

/// FR-R11 (screenbook p17) / FR-901: "Install & Activate eSIM" overview at
/// `/guides/install` (and the older `/guides/esim-setup-guide` link): the
/// four stages, the install-once warning, and "Start Step-by-Step Guide".
/// All copy is FR-901's ported web guide or p17's stage summaries -- no
/// claims beyond them.
class EsimSetupGuideScreen extends StatelessWidget {
  const EsimSetupGuideScreen({super.key});

  static const _stages = [
    (
      title: 'Buy a data package',
      body: 'Choose your destination and complete the payment.',
      accent: AppColors.primary,
    ),
    (
      title: 'Install the eSIM',
      body: 'Add the eSIM to your device using a QR code or direct '
          'installation.',
      accent: AppColors.sky,
    ),
    (
      title: 'Activate & set up',
      body: 'Turn on the eSIM, enable data roaming, and select it for '
          'mobile data.',
      accent: AppColors.warning,
    ),
    (
      title: 'Connect & enjoy',
      body: "You're ready! Start using your data abroad.",
      accent: AppColors.success,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('esim-setup-guide-screen'),
      backgroundColor: AppColors.lilac50,
      appBar: AppBar(
        backgroundColor: AppColors.lilac50,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Install &\nActivate eSIM',
                            style: AppTypography.title()),
                      ),
                      const SpotIllustration(
                        icon: Icons.phone_iphone_rounded,
                        secondaryIcon: Icons.sim_card_rounded,
                        size: 110,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Takes about two minutes. Install it a day or two before '
                    "you travel if you can -- it won't start using up your "
                    'validity until it actually connects to a network.',
                    style: AppTypography.body(color: AppColors.inkMuted),
                  ),
                  const SizedBox(height: 16),
                  for (var i = 0; i < _stages.length; i++) ...[
                    _StageCard(
                      key: ValueKey('install-guide-stage-$i'),
                      number: i + 1,
                      title: _stages[i].title,
                      body: _stages[i].body,
                      accent: _stages[i].accent,
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 6),
                  InfoBox(
                    icon: Icons.warning_amber_outlined,
                    text: 'An eSIM can only be installed once. If you delete '
                        "it from your phone, it usually can't be reinstalled "
                        '-- check your plan details, and contact Support '
                        'before removing it.',
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: PillButton(
                      key:
                          const ValueKey('esim-setup-guide-compatibility-link'),
                      label: 'Check device compatibility',
                      variant: PillButtonVariant.text,
                      fullWidth: false,
                      onPressed: () => context.push('/compatibility/devices'),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter, 8, AppSpacing.gutter, 16),
              child: PillButton(
                key: const ValueKey('install-guide-start'),
                label: 'Start Step-by-Step Guide  →',
                onPressed: () => context.push('/guides/install/steps'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StageCard extends StatelessWidget {
  const _StageCard({
    super.key,
    required this.number,
    required this.title,
    required this.body,
    required this.accent,
  });

  final int number;
  final String title;
  final String body;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: const [appCardShadow],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            // The digit in ink: accent-on-tint fails contrast for the
            // lighter accents (NFR 3:1); the tile keeps the accent tint.
            child: Text('$number', style: AppTypography.headline()),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.label()),
                const SizedBox(height: 2),
                Text(body,
                    style: AppTypography.caption(color: AppColors.inkMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// FR-R11 (screenbook p18): `/guides/install/steps` -- StepIndicator
/// (Install · Activate · Setup · Done), an iPhone/Android toggle (starts on
/// this phone's platform), the step's numbered sub-steps, and Back / "n of
/// 4" / Next. Done adds the "if it's not connecting" tips.
class InstallGuideStepsScreen extends StatefulWidget {
  const InstallGuideStepsScreen({super.key, this.initialPlatform});

  final GuidePlatform? initialPlatform;

  @override
  State<InstallGuideStepsScreen> createState() =>
      _InstallGuideStepsScreenState();
}

class _InstallGuideStepsScreenState extends State<InstallGuideStepsScreen> {
  late GuidePlatform _platform = widget.initialPlatform ??
      (Platform.isIOS ? GuidePlatform.ios : GuidePlatform.android);
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final steps = installGuideSteps(_platform);
    final step = steps[_step];
    final last = _step == steps.length - 1;

    return Scaffold(
      key: const ValueKey('install-guide-steps-screen'),
      backgroundColor: AppColors.lilac50,
      appBar: AppBar(
        backgroundColor: AppColors.lilac50,
        scrolledUnderElevation: 0,
        title: Text('Installation Guide', style: AppTypography.headline()),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
              child: StepIndicator(
                labels: [for (final s in steps) s.name],
                currentIndex: _step,
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
              child: SegmentedPill(
                expand: true,
                options: [for (final p in GuidePlatform.values) p.label],
                selectedIndex: _platform.index,
                onChanged: (i) =>
                    setState(() => _platform = GuidePlatform.values[i]),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                key: const ValueKey('install-guide-step-body'),
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
                children: [
                  Text('Step ${_step + 1}: ${step.title}',
                      key: const ValueKey('install-guide-step-title'),
                      style: AppTypography.headline()),
                  const SizedBox(height: 12),
                  for (var i = 0; i < step.items.length; i++)
                    _SubStep(number: i + 1, text: step.items[i]),
                  if (_platform == GuidePlatform.android && _step == 0)
                    Text(
                      'Menu names vary slightly by brand (Samsung, Xiaomi, '
                      'Oppo, etc.) -- look for "eSIM" or "Add SIM" under your '
                      'SIM/network settings.',
                      style: AppTypography.caption(color: AppColors.inkMuted),
                    ),
                  if (last) ...[
                    const SizedBox(height: 12),
                    Text("If it's not connecting",
                        style: AppTypography.label()),
                    const SizedBox(height: 8),
                    ListGroup(
                      key: const ValueKey('esim-setup-guide-troubleshooting'),
                      children: [
                        for (final item in setupGuideTroubleshooting)
                          ListRow(icon: Icons.wifi_outlined, title: item),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter, 8, AppSpacing.gutter, 16),
              child: Row(
                children: [
                  IconButton.outlined(
                    key: const ValueKey('install-guide-back'),
                    tooltip: 'Previous step',
                    onPressed:
                        _step == 0 ? null : () => setState(() => _step--),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: Text('${_step + 1} of ${steps.length}',
                        key: const ValueKey('install-guide-progress'),
                        textAlign: TextAlign.center,
                        style: AppTypography.body()),
                  ),
                  SizedBox(
                    width: 132,
                    child: PillButton(
                      key: const ValueKey('install-guide-next'),
                      label: last ? 'Done' : 'Next  →',
                      fullWidth: false,
                      onPressed: last
                          ? () => Navigator.of(context).maybePop()
                          : () => setState(() => _step++),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubStep extends StatelessWidget {
  const _SubStep({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: AppColors.lilac100,
            child: Text('$number',
                style: AppTypography.caption(color: AppColors.primary)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: AppTypography.body())),
        ],
      ),
    );
  }
}
