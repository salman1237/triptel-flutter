import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../account/application/app_version_provider.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/application/auth_state.dart';
import '../application/push_providers.dart';
import '../data/notifications_api.dart';

/// FR-G18: runs push for the app's lifetime (mounted once in TriptelApp,
/// like DeepLinkBridge): starts Firebase, keeps this install's token
/// registered to whoever is signed in, and opens the right screen when a
/// notification is tapped.
class PushBridge extends ConsumerStatefulWidget {
  const PushBridge({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PushBridge> createState() => _PushBridgeState();
}

class _PushBridgeState extends ConsumerState<PushBridge> {
  PushRegistrar? _registrar;
  StreamSubscription<Map<String, String>>? _opened;
  StreamSubscription<void>? _received;
  Map<String, String>? _pendingLaunch;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final messaging = ref.read(pushMessagingProvider);
    // No Firebase config in this build (tests, local builds): stop here.
    if (!await messaging.init() || !mounted) return;
    String? version;
    try {
      version = await ref.read(appVersionProvider.future);
    } catch (_) {}
    final registrar = PushRegistrar(
      messaging: messaging,
      api: ref.read(notificationsApiProvider),
      platform: Platform.isIOS ? 'ios' : 'android',
      appVersion: version,
    );
    if (!mounted || !await registrar.start() || !mounted) return;
    _registrar = registrar;
    _opened = messaging.onOpened.listen(_open);
    // No banner for a push about the screen already open (a reply in the
    // chat being read).
    messaging.showWhileOpen =
        (data) => topLocation(appRouter) != routeForPushData(data);
    _received = messaging.onReceived
        .listen((_) => ref.invalidate(notificationsProvider));
    _pendingLaunch = await messaging.initialOpened();
    _onAuth(ref.read(authNotifierProvider));
  }

  /// Only a resolved auth state counts: while the stored session is still
  /// being restored at launch the user isn't "signed out", and treating it
  /// so would delete and re-mint the token on every launch.
  void _onAuth(AsyncValue<AuthState> auth) {
    if (auth.isLoading || !auth.hasValue) return;
    final state = auth.value;
    _onSession(state is AuthAuthenticated ? state.token.userId : null);
  }

  void _onSession(String? userId) {
    _registrar?.onSession(userId);
    // A notification that launched the app is for a signed-in customer:
    // open it once their session has been restored, not over the splash.
    final launch = _pendingLaunch;
    if (userId != null && launch != null) {
      _pendingLaunch = null;
      _open(launch, fromLaunch: true);
    }
  }

  /// A push that launched the app can land before the router has settled on
  /// its first screen, which left the opened screen alone on the stack: Back
  /// closed the app (found on device 2026-12-20). So a launch open goes Home
  /// first, then pushes the target on top of it a frame later.
  void _open(Map<String, String> data, {bool fromLaunch = false}) {
    final route = routeForPushData(data);
    // The tapped push is new: whatever inbox is already loaded is stale.
    ref.invalidate(notificationsProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!fromLaunch) {
        if (shouldPushForNotification(topLocation(appRouter), route)) {
          appRouter.push(route);
        }
        return;
      }
      appRouter.go('/home');
      WidgetsBinding.instance
          .addPostFrameCallback((_) => appRouter.push(route));
    });
  }

  @override
  void dispose() {
    _opened?.cancel();
    _received?.cancel();
    _registrar?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AuthState>>(
        authNotifierProvider, (_, auth) => _onAuth(auth));
    return widget.child;
  }
}
