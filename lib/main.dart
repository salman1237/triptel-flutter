import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/deep_link_bridge.dart';
import 'app/router.dart';
import 'core/i18n/rtl_scope.dart';
import 'core/update/app_update.dart';
import 'core/theme/theme.dart';
import 'features/auth/presentation/auth_route_bridge.dart';
import 'features/bootstrap/presentation/bootstrap_gate.dart';
import 'features/notifications/presentation/push_bridge.dart';

void main() {
  runApp(const ProviderScope(child: TriptelApp()));
}

class TriptelApp extends StatelessWidget {
  const TriptelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Triptel',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      routerConfig: appRouter,
      scaffoldMessengerKey: appScaffoldMessengerKey,
      builder: (context, child) => DeepLinkBridge(
        child: AuthRouteBridge(
          // FR-G18 push + FR-G17 Play in-app updates, once per app run.
          child: PushBridge(
            child: AppUpdateBridge(
              child: RtlScope(
                child: BootstrapGate(child: child ?? const SizedBox.shrink()),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
