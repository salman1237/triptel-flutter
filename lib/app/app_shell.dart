import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/tokens.dart';
import '../core/theme/typography.dart';
import 'back_guards.dart';

/// FR-004 / FR-R03: 5-tab shell (Home · My eSIMs · Wallet · Support ·
/// Account), per the screenbook's support pages (p15/p25). Refer lives
/// inside Wallet.
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    this.exitApp = systemExitApp,
  });

  final StatefulNavigationShell navigationShell;

  /// FR-F08: what "Exit" in the confirm dialog does (tests inject a fake).
  final ExitApp exitApp;

  /// FR-F08: back on a tab root goes to Home first; back on Home asks
  /// "Exit Triptel?" before closing the app.
  Future<void> _onRootBack(BuildContext context) async {
    if (navigationShell.currentIndex != 0) {
      navigationShell.goBranch(0);
      return;
    }
    if (await showExitConfirmDialog(context)) await exitApp();
  }

  static const _tabs = [
    (icon: Icons.explore_outlined, selectedIcon: Icons.explore, label: 'Home'),
    (
      icon: Icons.sim_card_outlined,
      selectedIcon: Icons.sim_card,
      label: 'My eSIMs'
    ),
    (
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet,
      label: 'Wallet'
    ),
    (
      icon: Icons.chat_bubble_outline,
      selectedIcon: Icons.chat_bubble,
      label: 'Support'
    ),
    (icon: Icons.person_outline, selectedIcon: Icons.person, label: 'Account'),
  ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onRootBack(context);
      },
      child: Scaffold(
        key: const ValueKey('app-shell'),
        body: navigationShell,
        // FR-F16: a floating, rounded bar with an animated selected pill.
        bottomNavigationBar: ColoredBox(
          color: AppColors.lilac50,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.gutter - 4, 4, AppSpacing.gutter - 4, 10),
              child: Container(
                key: const ValueKey('floating-navbar'),
                height: 68,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.sheet),
                  boxShadow: const [appCardShadow],
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final slot = constraints.maxWidth / _tabs.length;
                    return Stack(
                      children: [
                        // Directional: in RTL the Row puts Home at the right,
                        // so the pill counts from the start edge too.
                        AnimatedPositionedDirectional(
                          key: const ValueKey('navbar-indicator'),
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          start: navigationShell.currentIndex * slot + 6,
                          top: 8,
                          bottom: 8,
                          width: slot - 12,
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.lilac100,
                              borderRadius: BorderRadius.all(
                                  Radius.circular(AppRadius.sheet - 8)),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < _tabs.length; i++)
                              Expanded(
                                child: _TabButton(
                                  key: ValueKey('tab-${_tabs[i].label}'),
                                  icon: _tabs[i].icon,
                                  selectedIcon: _tabs[i].selectedIcon,
                                  label: _tabs[i].label,
                                  selected: navigationShell.currentIndex == i,
                                  onTap: () => navigationShell.goBranch(
                                    i,
                                    initialLocation:
                                        i == navigationShell.currentIndex,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    super.key,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.inkMuted;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sheet - 8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: selected ? 1.12 : 1,
                duration: const Duration(milliseconds: 200),
                child: Icon(selected ? selectedIcon : icon,
                    color: color, size: 24),
              ),
              const SizedBox(height: 2),
              // Five tabs on a 360 dp phone at a large font: shrink, never
              // overflow or wrap.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label,
                    maxLines: 1,
                    style: AppTypography.caption(color: color).copyWith(
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
