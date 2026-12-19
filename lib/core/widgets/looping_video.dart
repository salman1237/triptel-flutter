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

  /// False while this sits in an offstage tab (IndexedStack turns tickers
  /// off there) or under a pushed route: the clip pauses instead of
  /// decoding in the background.
  bool _visible = true;

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.of(context);
    // Start decoding only once first on screen: FR-G16 preloads every tab,
    // and the Account tab's clip shouldn't spin up a decoder at launch.
    if (visible && !_started) {
      _started = true;
      _visible = true;
      _start();
      return;
    }
    if (visible == _visible) return;
    _visible = visible;
    final c = _controller;
    if (c == null || !_ready) return;
    visible ? c.play() : c.pause();
  }

  Future<void> _start() async {
    try {
      final controller = (widget.createController ??
          () => VideoPlayerController.asset(widget.asset,
              // Muted decoration: never take audio focus (it would pause
              // the customer's music or podcast).
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true)))();
      _controller = controller;
      await controller.initialize();
      if (!mounted) return;
      await controller.setVolume(0);
      await controller.setLooping(true);
      if (!mounted) return;
      setState(() => _ready = true);
      if (_visible) await controller.play();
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
