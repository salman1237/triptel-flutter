import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';

/// FR-F07: the sign-in / sign-up look. The shared reference is a bold
/// headline over full-bleed imagery; the app has no licensed photography
/// (Design_System.md §6 forbids third-party art), so the "imagery" is a
/// night → primary gradient with a composed travel motif (globe, plane,
/// signal, eSIM) drawn from icons. Purely decorative parts are excluded from
/// semantics.
class AuthHero extends StatelessWidget {
  const AuthHero({
    super.key,
    required this.headline,
    required this.subline,
  });

  final String headline;
  final String subline;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      key: const ValueKey('auth-hero'),
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.night, AppColors.primaryDeep, AppColors.primary],
          stops: [0, 0.55, 1],
        ),
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(AppRadius.sheet + 8),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(child: _TravelMotif(topInset: topInset)),
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.gutter,
              topInset + 12,
              AppSpacing.gutter,
              64,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  key: const ValueKey('auth-hero-logo-pill'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Image.asset(
                    'assets/branding/logo_light.png',
                    key: const ValueKey('auth-hero-logo'),
                    // The wordmark is ~4.1:1; a fixed box keeps the pill's
                    // size stable before the image decodes.
                    width: 92,
                    height: 22,
                    fit: BoxFit.contain,
                    semanticLabel: 'Triptel',
                  ),
                ),
                const SizedBox(height: 56),
                Text(
                  headline,
                  key: const ValueKey('auth-hero-headline'),
                  style: AppTypography.display(color: AppColors.surface)
                      .copyWith(height: 1.12),
                ),
                const SizedBox(height: 10),
                Text(
                  subline,
                  key: const ValueKey('auth-hero-subline'),
                  style: AppTypography.body(
                      color: AppColors.surface.withValues(alpha: 0.82)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TravelMotif extends StatelessWidget {
  const _TravelMotif({required this.topInset});

  /// The badges sit in the band beside the logo, above the headline (which
  /// starts ~106 dp under the inset), so they never cover text.
  final double topInset;

  @override
  Widget build(BuildContext context) {
    final faint = AppColors.surface.withValues(alpha: 0.07);
    return ExcludeSemantics(
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          PositionedDirectional(
            end: -60,
            bottom: -70,
            child: Icon(Icons.public, size: 260, color: faint),
          ),
          PositionedDirectional(
            end: 120,
            top: -40,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.sky.withValues(alpha: 0.14),
              ),
            ),
          ),
          PositionedDirectional(
            end: 20,
            top: topInset + 8,
            child:
                const _GlassBadge(icon: Icons.flight_takeoff_rounded, size: 48),
          ),
          PositionedDirectional(
            end: 80,
            top: topInset + 52,
            child: const _GlassBadge(icon: Icons.sim_card_outlined, size: 36),
          ),
          PositionedDirectional(
            end: 128,
            top: topInset + 10,
            child: const _GlassBadge(icon: Icons.wifi_rounded, size: 32),
          ),
        ],
      ),
    );
  }
}

class _GlassBadge extends StatelessWidget {
  const _GlassBadge({required this.icon, required this.size});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surface.withValues(alpha: 0.14),
        border: Border.all(color: AppColors.surface.withValues(alpha: 0.28)),
      ),
      child: Icon(icon, size: size * 0.5, color: AppColors.surface),
    );
  }
}

/// FR-F07: hero on top, then the form in a white card lifted over the
/// hero's curved edge. The whole page scrolls (keyboard-safe).
class AuthLayout extends StatelessWidget {
  const AuthLayout({
    super.key,
    required this.hero,
    required this.children,
    this.footer,
  });

  final AuthHero hero;
  final List<Widget> children;

  /// Under the card (e.g. "New to Triptel? Create an account").
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.lilac50,
      body: SingleChildScrollView(
        padding:
            EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            hero,
            // Card and footer move up together, so the card's lifted
            // offset leaves no gap above the footer.
            Transform.translate(
              offset: const Offset(0, -36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    key: const ValueKey('auth-form-card'),
                    margin: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.gutter),
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryDeep.withValues(alpha: 0.10),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                  if (footer != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.gutter),
                      child: footer,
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

/// FR-F07: a filled, rounded field with a leading icon.
InputDecoration authFieldDecoration({
  required String label,
  required IconData icon,
  Widget? suffix,
  String? helper,
}) {
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    labelText: label,
    helperText: helper,
    filled: true,
    fillColor: AppColors.lilac50,
    prefixIcon: Icon(icon, color: AppColors.primary),
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: border(AppColors.line),
    enabledBorder: border(AppColors.line),
    focusedBorder: border(AppColors.primary, 1.6),
  );
}

/// FR-F07: the show/hide toggle for a password field.
class PasswordVisibilityToggle extends StatelessWidget {
  const PasswordVisibilityToggle({
    super.key,
    required this.obscured,
    required this.onToggle,
  });

  final bool obscured;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: obscured ? 'Show password' : 'Hide password',
      icon: Icon(
        obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        color: AppColors.inkMuted,
      ),
      onPressed: onToggle,
    );
  }
}

/// FR-F07: "──── or ────" between the email and Google buttons.
class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(color: AppColors.line)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('or',
              style: AppTypography.caption(color: AppColors.inkMuted)),
        ),
        const Expanded(child: Divider(color: AppColors.line)),
      ],
    );
  }
}

/// FR-F07: the "New to Triptel? Create an account" / "Already have an
/// account? Sign in" switch under the card.
class AuthSwitchPrompt extends StatelessWidget {
  const AuthSwitchPrompt({
    super.key,
    required this.prompt,
    required this.action,
    required this.onTap,
  });

  final String prompt;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(prompt, style: AppTypography.body(color: AppColors.inkMuted)),
        TextButton(
          onPressed: onTap,
          child: Text(action,
              style: AppTypography.label(color: AppColors.primary)),
        ),
      ],
    );
  }
}
