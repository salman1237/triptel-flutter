import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/tokens.dart';

const splashVideoAsset = 'assets/branding/splash_screen.mp4';

/// FR-R01: the client's branded splash clip (4.5 s, white background, logo
/// animation ending on the "triptel / Connect Worldwide" lockup), played
/// once, muted. [onFinished] fires exactly once: when the clip ends, when it
/// can't initialise (no added delay -- the static logo splash takes over),
/// or after [maxDuration] as a guard against a stalled player.
class VideoSplash extends StatefulWidget {
  const VideoSplash({
    super.key,
    required this.onFinished,
    this.createController,
    this.maxDuration = const Duration(seconds: 8),
  });

  final VoidCallback onFinished;
  final VideoPlayerController Function()? createController;
  final Duration maxDuration;

  @override
  State<VideoSplash> createState() => _VideoSplashState();
}

class _VideoSplashState extends State<VideoSplash> {
  VideoPlayerController? _controller;
  Timer? _guard;
  bool _finished = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _guard = Timer(widget.maxDuration, _finish);
    _start();
  }

  Future<void> _start() async {
    try {
      final controller = (widget.createController ??
          () => VideoPlayerController.asset(splashVideoAsset))();
      _controller = controller;
      await controller.initialize();
      if (!mounted || _finished) return;
      await controller.setVolume(0);
      controller.addListener(_onTick);
      setState(() => _ready = true);
      await controller.play();
    } catch (_) {
      _finish();
    }
  }

  void _onTick() {
    final value = _controller?.value;
    if (value == null) return;
    if (value.hasError) {
      _finish();
      return;
    }
    final duration = value.duration;
    if (duration <= Duration.zero) return;
    // Some decoders stop a few frames short of the reported duration.
    final nearEnd =
        value.position >= duration - const Duration(milliseconds: 150);
    if (value.position >= duration || (nearEnd && !value.isPlaying)) {
      _finish();
    }
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    _guard?.cancel();
    widget.onFinished();
  }

  @override
  void dispose() {
    _guard?.cancel();
    final controller = _controller;
    if (controller != null) {
      controller.removeListener(_onTick);
      controller.dispose().catchError((_) {});
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return ColoredBox(
      key: const ValueKey('video-splash'),
      color: AppColors.surface,
      child: _ready && controller != null
          ? Center(
              child: AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: VideoPlayer(controller),
              ),
            )
          : const SizedBox.expand(),
    );
  }
}
