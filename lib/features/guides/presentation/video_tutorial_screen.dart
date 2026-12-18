import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/video_tutorials.dart';

/// FR-G08: one tutorial, full screen on black, with sound (unlike the
/// splash/welcome clips): play/pause, a scrubbable progress bar and the
/// time. Starts playing at once; replays from the start once finished.
class VideoTutorialScreen extends StatefulWidget {
  const VideoTutorialScreen({
    super.key,
    required this.tutorialId,
    this.createController,
  });

  final String tutorialId;

  /// Test seam; defaults to the tutorial's bundled asset.
  final VideoPlayerController Function(VideoTutorial)? createController;

  @override
  State<VideoTutorialScreen> createState() => _VideoTutorialScreenState();
}

class _VideoTutorialScreenState extends State<VideoTutorialScreen> {
  VideoTutorial? _tutorial;
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _tutorial = videoTutorialById(widget.tutorialId);
    final t = _tutorial;
    if (t != null) _start(t);
  }

  Future<void> _start(VideoTutorial t) async {
    try {
      final c = (widget.createController ??
          (t) => VideoPlayerController.asset(t.asset))(t);
      _controller = c;
      c.addListener(_onTick);
      await c.initialize();
      if (!mounted) return;
      setState(() {});
      await c.play();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    final c = _controller;
    if (c != null) {
      c.removeListener(_onTick);
      c.dispose().catchError((_) {});
    }
    super.dispose();
  }

  Future<void> _togglePlay() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final v = c.value;
    if (v.isPlaying) {
      await c.pause();
    } else {
      if (v.position >= v.duration) await c.seekTo(Duration.zero);
      await c.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _tutorial;
    final c = _controller;
    final ready = c != null && c.value.isInitialized;
    return Scaffold(
      key: const ValueKey('video-tutorial-screen'),
      backgroundColor: AppColors.night,
      appBar: AppBar(
        backgroundColor: AppColors.night,
        foregroundColor: AppColors.surface,
        title: Text(t?.title ?? 'Video tutorial',
            style: AppTypography.label(color: AppColors.surface)),
      ),
      body: SafeArea(
        child: t == null
            ? const Center(
                child: EmptyState(
                    icon: Icons.videocam_off_outlined,
                    message: "This video isn't available."))
            : _failed
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.gutter),
                      child: Text("This video couldn't play on this phone.",
                          key: const ValueKey('video-tutorial-failed'),
                          textAlign: TextAlign.center,
                          style: AppTypography.body(color: AppColors.surface)),
                    ),
                  )
                : Column(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: _togglePlay,
                          child: Center(
                            child: ready
                                ? AspectRatio(
                                    aspectRatio: c.value.aspectRatio,
                                    child: VideoPlayer(c),
                                  )
                                : Image.asset(t.poster, fit: BoxFit.contain),
                          ),
                        ),
                      ),
                      if (ready)
                        _Controls(controller: c, onToggle: _togglePlay),
                    ],
                  ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.controller, required this.onToggle});

  final VideoPlayerController controller;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final v = controller.value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 12),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('video-tutorial-play-pause'),
            tooltip: v.isPlaying ? 'Pause' : 'Play',
            onPressed: onToggle,
            iconSize: 36,
            color: AppColors.surface,
            icon: Icon(v.isPlaying
                ? Icons.pause_circle_filled_rounded
                : Icons.play_circle_fill_rounded),
          ),
          Expanded(
            child: SizedBox(
              height: 48,
              child: Center(
                child: VideoProgressIndicator(
                  controller,
                  key: const ValueKey('video-tutorial-progress'),
                  allowScrubbing: true,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  colors: VideoProgressColors(
                    playedColor: AppColors.primaryBright,
                    bufferedColor: AppColors.surface.withValues(alpha: 0.4),
                    backgroundColor: AppColors.surface.withValues(alpha: 0.2),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${formatClipLength(v.position)} / ${formatClipLength(v.duration)}',
            key: const ValueKey('video-tutorial-time'),
            style: AppTypography.caption(color: AppColors.surface),
          ),
        ],
      ),
    );
  }
}
