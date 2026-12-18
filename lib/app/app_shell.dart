import 'package:curved_navigation_bar/curved_navigation_bar.dart';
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
    final current = navigationShell.currentIndex;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onRootBack(context);
      },
      child: Scaffold(
        key: const ValueKey('app-shell'),
        backgroundColor: AppColors.lilac50,
        body: navigationShell,
        // FR-G11 (the user's pick, 2026-12-18): `curved_navigation_bar`.
        // The selected tab rises into the curve as a purple circle; the
        // others show icon + label. The package draws its own bottom
        // padding-free bar, so the system inset is added below it.
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CurvedNavigationBar(
              key: const ValueKey('curved-navbar'),
              index: current,
              height: 68,
              color: AppColors.surface,
              buttonBackgroundColor: AppColors.primary,
              backgroundColor: AppColors.lilac50,
              animationCurve: Curves.easeOutCubic,
              animationDuration: const Duration(milliseconds: 380),
              items: [
                for (var i = 0; i < _tabs.length; i++)
                  _TabItem(
                    key: ValueKey('tab-${_tabs[i].label}'),
                    icon: _tabs[i].icon,
                    selectedIcon: _tabs[i].selectedIcon,
                    label: _tabs[i].label,
                    selected: current == i,
                  ),
              ],
              onTap: (i) => navigationShell.goBranch(
                i,
                initialLocation: i == navigationShell.currentIndex,
              ),
            ),
            ColoredBox(
              color: AppColors.surface,
              child: SizedBox(width: double.infinity, height: bottomInset),
            ),
          ],
        ),
      ),
    );
  }
}

/// One curved-navbar item. The package shows the selected item twice --
/// faded out in the row, and raised inside the purple circle -- so the
/// selected one is a white icon (it lives in the circle) and the rest are
/// icon + label.
class _TabItem extends StatelessWidget {
  const _TabItem({
    super.key,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: selected
          ? Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(selectedIcon, color: AppColors.surface, size: 26),
            )
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: AppColors.inkMuted, size: 24),
                  const SizedBox(height: 2),
                  // Five tabs on a 360 dp phone at a large font: shrink,
                  // never overflow or wrap.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        maxLines: 1,
                        style: AppTypography.caption(color: AppColors.inkMuted)
                            .copyWith(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
    );
  }
}
