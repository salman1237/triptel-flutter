import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/looping_video.dart';
import '../../../core/widgets/widgets.dart';
import '../application/welcome_providers.dart';

/// The traveller clip under a dark gradient, so white text on it stays
/// readable whatever frame is playing. Shared by the welcome and the
/// signed-out Account header (FR-G02). Without the clip (still loading,
/// or it can't play) the deep brand gradient stands in.
class WelcomeVideoBackdrop extends StatelessWidget {
  const WelcomeVideoBackdrop({super.key, this.createVideo});

  /// Test seam passed to [LoopingVideo].
  final LoopingVideo Function(Widget fallback)? createVideo;

  @override
  Widget build(BuildContext context) {
    const fallback = DecoratedBox(
      key: ValueKey('welcome-video-fallback'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primary, AppColors.night],
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        createVideo?.call(fallback) ??
            const LoopingVideo(asset: welcomeVideoAsset, fallback: fallback),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, 0.35, 1],
              colors: [
                AppColors.night.withValues(alpha: 0.35),
                AppColors.night.withValues(alpha: 0.05),
                AppColors.night.withValues(alpha: 0.92),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The Triptel wordmark in white, for use over the video.
class WelcomeLogo extends StatelessWidget {
  const WelcomeLogo({super.key, this.width = 140});

  final double width;

  @override
  Widget build(BuildContext context) => ColorFiltered(
        colorFilter: const ColorFilter.mode(AppColors.surface, BlendMode.srcIn),
        child: Image.asset(
          'assets/branding/logo_light.png',
          width: width,
          semanticLabel: 'Triptel',
        ),
      );
}

/// FR-G02: the full-screen video entry layout -- the traveller clip behind
/// the logo (with an optional [trailing] widget beside it), a headline, a
/// subline and [actions] at the bottom. Shared by the welcome and the
/// signed-out Account tab so they look the same. Scrolls only if it must
/// (a small phone at text scale 1.3).
class WelcomeVideoLayout extends StatelessWidget {
  const WelcomeVideoLayout({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actions,
    this.trailing,
    this.titleKey,
    this.createVideo,
  });

  final String title;
  final String subtitle;
  final List<Widget> actions;
  final Widget? trailing;
  final Key? titleKey;
  final LoopingVideo Function(Widget fallback)? createVideo;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        WelcomeVideoBackdrop(createVideo: createVideo),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.gutter),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            const WelcomeLogo(key: ValueKey('welcome-logo')),
                            const Spacer(),
                            if (trailing != null) trailing!,
                          ],
                        ),
                        const Spacer(),
                        Text(
                          title,
                          key: titleKey,
                          style:
                              AppTypography.display(color: AppColors.surface),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          subtitle,
                          style: AppTypography.body(
                              color: AppColors.surface.withValues(alpha: 0.9)),
                        ),
                        const SizedBox(height: 28),
                        ...actions,
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The white-outline pill used over the video. The regular secondary pill
/// (primary text) is ~2.6:1 on the dark overlay, under WCAG AA.
class WelcomeOutlineButton extends StatelessWidget {
  const WelcomeOutlineButton(
      {super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.surface,
          side: const BorderSide(color: AppColors.surface, width: 1.5),
          minimumSize: const Size.fromHeight(56),
          shape: const StadiumBorder(),
        ),
        child:
            Text(label, style: AppTypography.label(color: AppColors.surface)),
      );
}

/// FR-G02 (Eskimo's entry screen, in Triptel colours): shown after the
/// splash on every cold start while signed out. The traveller clip loops
/// behind the logo, a headline and three ways in: Create account, Log in,
/// or Continue as guest. Any of them dismisses it for this launch; a deep
/// link never lands here (router redirect).
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key, this.createVideo});

  /// Test seam for the background clip.
  final LoopingVideo Function(Widget fallback)? createVideo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void leave(String? push) {
      ref.read(welcomeDismissedProvider.notifier).state = true;
      context.go('/home');
      if (push != null) context.push(push);
    }

    return Scaffold(
      key: const ValueKey('welcome-screen'),
      backgroundColor: AppColors.night,
      body: WelcomeVideoLayout(
        createVideo: createVideo,
        titleKey: const ValueKey('welcome-title'),
        title: 'Travel anywhere.\nStay connected.',
        subtitle: 'Global eSIMs, affordable data and smarter travel '
            'connectivity in one app.',
        actions: [
          PillButton(
            key: const ValueKey('welcome-create-account'),
            label: 'Create account',
            onPressed: () => leave('/register'),
          ),
          const SizedBox(height: 12),
          WelcomeOutlineButton(
            key: const ValueKey('welcome-log-in'),
            label: 'Log in',
            onPressed: () => leave('/login'),
          ),
          const SizedBox(height: 4),
          TextButton(
            key: const ValueKey('welcome-guest'),
            onPressed: () => leave(null),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.surface,
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text('Continue as guest',
                style: AppTypography.label(color: AppColors.surface)),
          ),
        ],
      ),
    );
  }
}
