import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/platform_providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/video_tutorials.dart';

/// FR-G08: "Video tutorials" on the Support tab -- a horizontal row of
/// poster cards (title, length); a tap plays the clip full screen.
class VideoTutorialsSection extends ConsumerWidget {
  const VideoTutorialsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tutorials = tutorialsFor(isAndroid: ref.watch(isAndroidProvider));
    if (tutorials.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('video-tutorials'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Video tutorials'),
        const SizedBox(height: 12),
        SizedBox(
          height: 280,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: tutorials.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) => _TutorialCard(tutorial: tutorials[i]),
          ),
        ),
      ],
    );
  }
}

class _TutorialCard extends StatelessWidget {
  const _TutorialCard({required this.tutorial});

  final VideoTutorial tutorial;

  @override
  Widget build(BuildContext context) {
    final length = formatClipLength(tutorial.length);
    return Semantics(
      button: true,
      label: 'Play video: ${tutorial.title}, $length',
      // excludeSemantics drops the InkWell's own action: re-expose it.
      onTap: () => context.push('/support/tutorials/${tutorial.id}'),
      excludeSemantics: true,
      child: SizedBox(
        width: 150,
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.field),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('video-tutorial-${tutorial.id}'),
            onTap: () => context.push('/support/tutorials/${tutorial.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    Image.asset(tutorial.poster,
                        width: 150,
                        height: 180,
                        fit: BoxFit.cover,
                        // The top holds the clip's own title caption.
                        alignment: Alignment.topCenter),
                    const Positioned.fill(
                      child: Center(
                        child: CircleAvatar(
                          radius: 22,
                          backgroundColor: AppColors.surface,
                          child: Icon(Icons.play_arrow_rounded,
                              size: 30, color: AppColors.primary),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.night.withValues(alpha: 0.75),
                          borderRadius:
                              BorderRadius.circular(AppRadius.smallTag),
                        ),
                        child: Text(length,
                            style: AppTypography.caption(
                                color: AppColors.surface)),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Text(
                    tutorial.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.label(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
