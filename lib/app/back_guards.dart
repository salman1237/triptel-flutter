import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/tokens.dart';
import '../core/theme/typography.dart';
import '../core/widgets/widgets.dart';

/// FR-F08: Android back never closes the app from a page that has nothing
/// under it (reached by a deep link, a notification or `go`): it goes Home
/// instead. Pages with a page below pop normally.
class HomeFallbackBackGuard extends StatelessWidget {
  const HomeFallbackBackGuard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // `isFirst` is re-read whenever the route stack changes.
    final isFirst = ModalRoute.of(context)?.isFirst ?? false;
    return PopScope(
      canPop: !isFirst,
      // Every PopScope on a route hears a blocked pop, including one an
      // inner screen blocked for itself (e.g. KYC closing its form): act
      // only when this page really is the bottom of the stack.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isFirst) context.go('/home');
      },
      child: child,
    );
  }
}

/// FR-F08: for a root page outside the tabs (the first-launch welcome):
/// back asks "Exit Triptel?" instead of closing straight away.
class ExitConfirmBackGuard extends StatelessWidget {
  const ExitConfirmBackGuard({
    super.key,
    required this.child,
    this.exitApp = systemExitApp,
  });

  final Widget child;
  final ExitApp exitApp;

  @override
  Widget build(BuildContext context) {
    final isFirst = ModalRoute.of(context)?.isFirst ?? false;
    return PopScope(
      canPop: !isFirst,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !isFirst) return;
        if (await showExitConfirmDialog(context)) await exitApp();
      },
      child: child,
    );
  }
}

/// FR-F08: the last step out of the app. True = the user chose to exit.
Future<bool> showExitConfirmDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('exit-confirm-dialog'),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card)),
      icon: const Icon(Icons.logout_rounded, color: AppColors.primary),
      title: Text('Exit Triptel?',
          textAlign: TextAlign.center, style: AppTypography.headline()),
      content: Text(
        'You can come back any time. Your eSIMs keep working.',
        textAlign: TextAlign.center,
        style: AppTypography.body(color: AppColors.inkMuted),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        Row(
          children: [
            Expanded(
              child: PillButton(
                key: const ValueKey('exit-confirm-stay'),
                label: 'Stay',
                variant: PillButtonVariant.secondary,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: PillButton(
                key: const ValueKey('exit-confirm-exit'),
                label: 'Exit',
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  return result ?? false;
}

/// FR-F08: closes the app. Injectable so tests can observe it.
typedef ExitApp = Future<void> Function();

Future<void> systemExitApp() => SystemNavigator.pop();
