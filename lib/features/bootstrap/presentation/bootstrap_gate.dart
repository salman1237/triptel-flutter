import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/widgets.dart';
import '../../onboarding/application/welcome_providers.dart';
import '../application/bootstrap_providers.dart';
import 'maintenance_screen.dart';
import 'splash_screen.dart';
import 'video_splash.dart';

/// Builds the cold-start splash; calls `onFinished` once it's done playing.
typedef SplashBuilder = Widget Function(VoidCallback onFinished);

/// FR-R01: the video splash by default; tests and previews inject their own.
final splashBuilderProvider = Provider<SplashBuilder>(
  (ref) => (onFinished) => VideoSplash(onFinished: onFinished),
);

/// Root widget (FR-002/FR-003/FR-R01): the video splash plays first while
/// bootstrap loads in parallel; the app moves on only once **both** are done
/// (the static logo [SplashScreen] covers a bootstrap that outlasts the
/// clip). Then a blocking [MaintenanceScreen] when `maintenance_mode`,
/// otherwise [child].
class BootstrapGate extends ConsumerStatefulWidget {
  const BootstrapGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<BootstrapGate> createState() => _BootstrapGateState();
}

class _BootstrapGateState extends ConsumerState<BootstrapGate> {
  bool _splashDone = false;

  void _onSplashFinished() {
    if (mounted && !_splashDone) setState(() => _splashDone = true);
  }

  @override
  Widget build(BuildContext context) {
    // Watched before the splash check so bootstrap starts loading at once,
    // in parallel with the clip.
    final bootstrap = ref.watch(bootstrapProvider);
    // FR-R04 / FR-G02: the router's welcome redirect reads this
    // synchronously, so it must be loaded before the app (and its router)
    // is shown.
    final storedSession = ref.watch(storedSessionAtLaunchProvider);
    if (!_splashDone) {
      return ref.read(splashBuilderProvider)(_onSplashFinished);
    }

    if (storedSession.isLoading) return const SplashScreen();

    return bootstrap.when(
      loading: () => const SplashScreen(),
      error: (error, stack) => Scaffold(
        body: Center(
          child: ErrorState(
            message: "Couldn't reach Triptel. Check your connection and retry.",
            onRetry: () => ref.invalidate(bootstrapProvider),
          ),
        ),
      ),
      data: (data) => data.settings.maintenanceMode
          ? MaintenanceScreen(
              settings: data.settings,
              onRetry: () => ref.invalidate(bootstrapProvider),
            )
          : widget.child,
    );
  }
}
