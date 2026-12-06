import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/onboarding_providers.dart';

/// One welcome slide. Headlines and body copy are the screenbook's own
/// (p01, p17, p25) -- marketing lines, no facts that need an API behind them.
typedef WelcomeSlide = ({
  IconData icon,
  IconData secondaryIcon,
  Color accent,
  String title,
  String body,
});

const List<WelcomeSlide> welcomeSlides = [
  (
    icon: Icons.luggage_rounded,
    secondaryIcon: Icons.flight_rounded,
    accent: AppColors.primary,
    title: 'Travel Anywhere.\nStay Connected.',
    body: 'Global eSIMs, affordable data and smarter travel connectivity '
        'in one app.',
  ),
  (
    icon: Icons.sim_card_rounded,
    secondaryIcon: Icons.bolt_rounded,
    accent: AppColors.sky,
    title: 'Instant activation.\nGreat prices.',
    body: 'Buy a data package, install the eSIM, connect & enjoy.',
  ),
  (
    icon: Icons.support_agent_rounded,
    secondaryIcon: Icons.chat_bubble_rounded,
    accent: AppColors.promo,
    title: "Need help?\nWe're here 24/7",
    body: 'Get instant answers from our AI assistant or chat with a human '
        'agent.',
  ),
];

/// FR-R04 (screenbook p01): first-launch welcome. Swipe through the
/// slides; "Get Started" on any of them marks onboarding seen and opens
/// Home. Shown once per install, never on a deep link (router redirect).
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await ref.read(onboardingSeenProvider.notifier).markSeen();
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('welcome-screen'),
      backgroundColor: AppColors.lilac50,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
          child: Column(
            children: [
              const SizedBox(height: 24),
              Image.asset(
                'assets/branding/logo_light.png',
                key: const ValueKey('welcome-logo'),
                width: 150,
                semanticLabel: 'Triptel',
              ),
              Expanded(
                child: PageView.builder(
                  key: const ValueKey('welcome-pages'),
                  controller: _controller,
                  itemCount: welcomeSlides.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, i) {
                    final slide = welcomeSlides[i];
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          slide.title,
                          key: ValueKey('welcome-title-$i'),
                          textAlign: TextAlign.center,
                          style: AppTypography.display(),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          slide.body,
                          textAlign: TextAlign.center,
                          style: AppTypography.body(color: AppColors.inkMuted),
                        ),
                        const SizedBox(height: 32),
                        SpotIllustration(
                          icon: slide.icon,
                          secondaryIcon: slide.secondaryIcon,
                          accent: slide.accent,
                          size: 190,
                        ),
                      ],
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < welcomeSlides.length; i++)
                    AnimatedContainer(
                      key: ValueKey('welcome-dot-$i'),
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _page ? 20 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color:
                            i == _page ? AppColors.primary : AppColors.lilac200,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              PillButton(
                key: const ValueKey('welcome-get-started'),
                label: 'Get Started  →',
                onPressed: _start,
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
