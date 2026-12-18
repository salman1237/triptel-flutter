/// FR-G08: one bundled how-to video. Bundled, not streamed: a traveller
/// most needs these abroad, often without data (DECISIONS 2026-12-18).
class VideoTutorial {
  const VideoTutorial({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.asset,
    required this.poster,
    required this.length,
    this.androidOnly = false,
  });

  /// The eSIM adapter is Android-only (Rules: iOS shows no adapter entry
  /// points at all), so its how-to is too.
  final bool androidOnly;

  /// Route id: `/support/tutorials/<id>`.
  final String id;
  final String title;
  final String subtitle;
  final String asset;
  final String poster;
  final Duration length;
}

/// FR-G08: the client's tutorials, in the order a customer meets them.
/// Titles are the clips' own opening captions. Adding one is one file in
/// `assets/videos/`, one poster, one entry here.
const videoTutorials = <VideoTutorial>[
  VideoTutorial(
    id: 'buy-install',
    title: 'How to get a Triptel eSIM',
    subtitle: 'Pick a plan, pay, install and go online',
    asset: 'assets/videos/tutorial_buy_install.mp4',
    poster: 'assets/videos/posters/tutorial_buy_install.jpg',
    length: Duration(milliseconds: 43500),
  ),
  VideoTutorial(
    id: 'adapter',
    title: 'No eSIM on your phone?',
    subtitle: 'Install your eSIM on the Triptel adapter',
    asset: 'assets/videos/tutorial_adapter.mp4',
    poster: 'assets/videos/posters/tutorial_adapter.jpg',
    length: Duration(milliseconds: 55700),
    androidOnly: true,
  ),
  VideoTutorial(
    id: 'troubleshooting',
    title: 'eSIM not working abroad?',
    subtitle: 'Roaming, airplane mode and getting help',
    asset: 'assets/videos/tutorial_troubleshooting.mp4',
    poster: 'assets/videos/posters/tutorial_troubleshooting.jpg',
    length: Duration(milliseconds: 49400),
  ),
];

/// The tutorials this platform shows (FR-G08).
List<VideoTutorial> tutorialsFor({required bool isAndroid}) => [
      for (final t in videoTutorials)
        if (isAndroid || !t.androidOnly) t,
    ];

VideoTutorial? videoTutorialById(String id) {
  for (final t in videoTutorials) {
    if (t.id == id) return t;
  }
  return null;
}

/// "0:43" -- minutes and zero-padded seconds, rounded to the nearest second.
String formatClipLength(Duration d) {
  final total = (d.inMilliseconds / 1000).round();
  return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
}
