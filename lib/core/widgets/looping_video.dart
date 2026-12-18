import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// FR-G02: a muted, looping video that fills its box (cover, never
/// letterboxed) -- the welcome's and the signed-out Account header's
/// traveller clip. Until the clip is ready, or if it can't play at all (no
/// decoder, missing asset, a test without the plugin), [fallback] is shown
/// instead, so the screen around it always works.
class LoopingVideo extends StatefulWidget {
  const LoopingVideo({
    super.key,
    required this.asset,
    required this.fallback,
    this.createController,
  });

  final String asset;
  final Widget fallback;

  /// Test seam; defaults to `VideoPlayerController.asset(asset)`.
  final VideoPlayerController Function()? createController;

  @override
  State<LoopingVideo> createState() => _LoopingVideoState();
}

class _LoopingVideoState extends State<LoopingVideo> {
  VideoPlayerController? _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final controller = (widget.createController ??
          () => VideoPlayerController.asset(widget.asset))();
      _controller = controller;
      await controller.initialize();
      if (!mounted) return;
      await controller.setVolume(0);
      await controller.setLooping(true);
      if (!mounted) return;
      setState(() => _ready = true);
      await controller.play();
    } catch (_) {
      // The fallback stays up; nothing else depends on the clip.
    }
  }

  @override
  void dispose() {
    _controller?.dispose().catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (!_ready || controller == null) {
      return SizedBox.expand(child: widget.fallback);
    }
    return SizedBox.expand(
      child: FittedBox(
        key: const ValueKey('looping-video'),
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: controller.value.size.width,
          height: controller.value.size.height,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}
