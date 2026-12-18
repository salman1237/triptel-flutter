import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:triptel/core/platform/platform_providers.dart';
import 'package:triptel/features/guides/application/video_tutorials.dart';
import 'package:triptel/features/guides/presentation/video_tutorial_screen.dart';
import 'package:triptel/features/guides/presentation/video_tutorials_section.dart';
import 'package:video_player/video_player.dart';

class _FakeController extends VideoPlayerController {
  _FakeController() : super.asset('x.mp4');

  int plays = 0;
  int pauses = 0;
  Duration? seekedTo;

  @override
  Future<void> initialize() async {
    value = const VideoPlayerValue(
      duration: Duration(milliseconds: 43500),
      size: Size(576, 1024),
      isInitialized: true,
    );
  }

  @override
  Future<void> play() async {
    plays++;
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> pause() async {
    pauses++;
    value = value.copyWith(isPlaying: false);
  }

  @override
  Future<void> seekTo(Duration position) async {
    seekedTo = position;
    value = value.copyWith(position: position);
  }
}

void main() {
  test('FR-G08: every tutorial is bundled, with its poster, and declared', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- assets/videos/\n'));
    expect(pubspec, contains('- assets/videos/posters/'));
    expect(videoTutorials, hasLength(3));
    expect(videoTutorials.map((t) => t.id).toSet(), hasLength(3));
    for (final t in videoTutorials) {
      expect(File(t.asset).existsSync(), isTrue, reason: t.asset);
      expect(File(t.poster).existsSync(), isTrue, reason: t.poster);
      expect(t.length, greaterThan(const Duration(seconds: 10)));
    }
    expect(videoTutorialById('adapter')!.title, 'No eSIM on your phone?');
    expect(videoTutorialById('nope'), isNull);
  });

  test('FR-G08: the adapter how-to is Android-only', () {
    expect(tutorialsFor(isAndroid: true).map((t) => t.id),
        ['buy-install', 'adapter', 'troubleshooting']);
    expect(tutorialsFor(isAndroid: false).map((t) => t.id),
        ['buy-install', 'troubleshooting']);
  });

  test('FR-G08: clip lengths read like a player', () {
    expect(formatClipLength(const Duration(milliseconds: 43500)), '0:44');
    expect(formatClipLength(const Duration(seconds: 65)), '1:05');
    expect(formatClipLength(Duration.zero), '0:00');
  });

  testWidgets('FR-G08: the section lists each tutorial; a tap opens it',
      (tester) async {
    String? opened;
    final router = GoRouter(initialLocation: '/s', routes: [
      GoRoute(
          path: '/s',
          builder: (c, s) => const Scaffold(
              body: SingleChildScrollView(child: VideoTutorialsSection()))),
      GoRoute(
          path: '/support/tutorials/:id',
          builder: (c, s) {
            opened = s.pathParameters['id'];
            return const Text('player');
          }),
    ]);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(ProviderScope(
        overrides: [isAndroidProvider.overrideWithValue(true)],
        child: MaterialApp.router(routerConfig: router)));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('video-tutorial-adapter')), findsOneWidget);
    // Screen readers can press a card (excludeSemantics keeps the tap).
    expect(
        tester.getSemantics(
            find.byKey(const ValueKey('video-tutorial-buy-install'))),
        matchesSemantics(
            hasTapAction: true,
            isButton: true,
            label: 'Play video: How to get a Triptel eSIM, 0:44'));
    handle.dispose();

    expect(find.text('Video tutorials'), findsOneWidget);
    expect(find.text('How to get a Triptel eSIM'), findsOneWidget);
    expect(find.text('0:44'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('video-tutorial-buy-install')));
    await tester.pumpAndSettle();
    expect(opened, 'buy-install');
  });

  testWidgets('FR-G08: the player plays at once; tap pauses and resumes',
      (tester) async {
    final c = _FakeController();
    await tester.pumpWidget(MaterialApp(
        home: VideoTutorialScreen(
            tutorialId: 'buy-install', createController: (_) => c)));
    await tester.pump();
    await tester.pump();

    expect(c.plays, 1);
    expect(find.text('How to get a Triptel eSIM'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('video-tutorial-progress')), findsOneWidget);
    expect(find.text('0:00 / 0:44'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('video-tutorial-play-pause')));
    await tester.pump();
    expect(c.pauses, 1);

    // Finished: play starts again from the beginning.
    c.value = c.value.copyWith(position: const Duration(milliseconds: 43500));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-tutorial-play-pause')));
    await tester.pump();
    expect(c.seekedTo, Duration.zero);
    expect(c.plays, 2);
  });

  testWidgets('FR-G08: an unknown id or a clip that cannot play says so',
      (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: VideoTutorialScreen(tutorialId: 'nope')));
    await tester.pump();
    expect(find.text("This video isn't available."), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
        home: VideoTutorialScreen(
            key: const ValueKey('second'),
            tutorialId: 'adapter',
            createController: (_) => throw Exception('no decoder'))));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-tutorial-failed')), findsOneWidget);
  });
}
