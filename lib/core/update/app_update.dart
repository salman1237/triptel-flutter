import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_update/in_app_update.dart';

/// FR-G17 (the user's ask, 2026-12-19): "auto updater from playstore so that
/// next version will help users to update their apps".
///
/// Google Play's In-App Updates API: on launch, if Play has a newer version
/// of co.triptel.app, it downloads in the background (a *flexible* update:
/// the customer keeps using the app), then a snackbar offers "Restart" to
/// install it. A release uploaded with in-app update priority >= 4 (Play
/// Developer API) is installed *immediately* instead (full-screen Play UI)
/// -- for a must-have fix.
///
/// Only works for a copy installed from Google Play: a sideloaded or debug
/// install gets an error from Play, which is ignored (no update UI at all).
enum UpdateAction { none, flexible, immediate }

/// Pure decision, so it's tested without Play.
UpdateAction decideUpdate({
  required bool available,
  required bool immediateAllowed,
  required bool flexibleAllowed,
  required int priority,
}) {
  if (!available) return UpdateAction.none;
  if (priority >= 4 && immediateAllowed) return UpdateAction.immediate;
  if (flexibleAllowed) return UpdateAction.flexible;
  if (immediateAllowed) return UpdateAction.immediate;
  return UpdateAction.none;
}

abstract class AppUpdater {
  /// Checks Play; starts the update it decides on. Returns true when a
  /// flexible update has finished downloading and needs [completeUpdate].
  Future<bool> checkAndStart();

  /// Installs a downloaded flexible update (the app restarts).
  Future<void> completeUpdate();
}

class PlayAppUpdater implements AppUpdater {
  @override
  Future<bool> checkAndStart() async {
    if (!Platform.isAndroid || !kReleaseMode) return false;
    try {
      final info = await InAppUpdate.checkForUpdate();
      // Downloaded in an earlier session but never installed: Play still
      // reports updateAvailable, and starting the flexible flow again would
      // wait for a DOWNLOADED transition that never comes. Offer the
      // restart straight away.
      if (info.installStatus == InstallStatus.downloaded) return true;
      final action = decideUpdate(
        available:
            info.updateAvailability == UpdateAvailability.updateAvailable,
        immediateAllowed: info.immediateUpdateAllowed,
        flexibleAllowed: info.flexibleUpdateAllowed,
        priority: info.updatePriority,
      );
      switch (action) {
        case UpdateAction.none:
          return false;
        case UpdateAction.immediate:
          await InAppUpdate.performImmediateUpdate();
          return false;
        case UpdateAction.flexible:
          final result = await InAppUpdate.startFlexibleUpdate();
          return result == AppUpdateResult.success;
      }
    } catch (e) {
      // Not installed from Play, Play Store missing/outdated, offline, ...
      debugPrint('in-app update check skipped: $e');
      return false;
    }
  }

  @override
  Future<void> completeUpdate() async {
    try {
      await InAppUpdate.completeFlexibleUpdate();
    } catch (e) {
      debugPrint('in-app update install failed: $e');
    }
  }
}

final appUpdaterProvider = Provider<AppUpdater>((ref) => PlayAppUpdater());

/// The app-wide snackbar host (MaterialApp.router.scaffoldMessengerKey), so
/// the update prompt can show over whatever screen is open.
final appScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Runs the update check once per launch (mounted once in TriptelApp).
class AppUpdateBridge extends ConsumerStatefulWidget {
  const AppUpdateBridge({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppUpdateBridge> createState() => _AppUpdateBridgeState();
}

class _AppUpdateBridgeState extends ConsumerState<AppUpdateBridge> {
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final updater = ref.read(appUpdaterProvider);
    final ready = await updater.checkAndStart();
    if (!ready || !mounted) return;
    appScaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        key: const ValueKey('app-update-ready'),
        content: const Text('A new version of Triptel is ready.'),
        duration: const Duration(days: 1),
        action: SnackBarAction(
          label: 'Restart',
          onPressed: updater.completeUpdate,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
