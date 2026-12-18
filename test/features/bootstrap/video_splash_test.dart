import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/bootstrap/presentation/video_splash.dart';
import 'package:video_player/video_player.dart';

/// A controller with no platform behind it: [initialize] does what the test
/// says, and the test drives `value` to simulate playback.
class _FakeController extends VideoPlayerController {
  _FakeController({this.failInit = false, this.hangInit = false})
      : super.asset(splashVideoAsset);

  final bool failInit;
  final bool hangInit;
  bool played = false;
  double? volume;

  @override
  Future<void> initialize() async {
    if (failInit) throw Exception('no decoder');
    if (hangInit) return Completer<void>().future;
    value = const VideoPlayerValue(
      duration: Duration(milliseconds: 4500),
      size: Size(1080, 1920),
      isInitialized: true,
    );
  }

  @override
  Future<void> setVolume(double volume) async => this.volume = volume;

  @override
  Future<void> play() async {
    played = true;
    value = value.copyWith(isPlaying: true);
  }
}

Future<void> _pump(
    WidgetTester tester, _FakeController controller, VoidCallback onFinished,
    {Duration maxDuration = const Duration(seconds: 8)}) async {
  await tester.pumpWidget(MaterialApp(
    home: VideoSplash(
      onFinished: onFinished,
      createController: () => controller,
      maxDuration: maxDuration,
    ),
  ));
  await tester.pump();
}

void main() {
  test('FR-G01: the splash is the new bundled clip', () {
    expect(splashVideoAsset, 'assets/videos/splash.mp4');
    expect(File(splashVideoAsset).existsSync(), isTrue);
    expect(
        File('pubspec.yaml').readAsStringSync(), contains('- assets/videos/'));
  });

  testWidgets('FR-G01: the clip fills the screen (cover), never letterboxed',
      (tester) async {
    final controller = _FakeController();
    await _pump(tester, controller, () {});
    final fitted = tester
        .widget<FittedBox>(find.byKey(const ValueKey('video-splash-cover')));
    expect(fitted.fit, BoxFit.cover);
    expect(find.byType(AspectRatio), findsNothing);
    // The cover box spans the whole test surface.
    expect(tester.getSize(find.byKey(const ValueKey('video-splash-cover'))),
        tester.getSize(find.byType(MaterialApp)));
  });

  testWidgets('plays muted and finishes exactly once when the clip ends',
      (tester) async {
    final controller = _FakeController();
    var finished = 0;
    await _pump(tester, controller, () => finished++);

    expect(controller.played, isTrue);
    expect(controller.volume, 0);
    expect(finished, 0);

    controller.value =
        controller.value.copyWith(position: const Duration(milliseconds: 2000));
    await tester.pump();
    expect(finished, 0);

    controller.value = controller.value.copyWith(
        position: const Duration(milliseconds: 4500), isPlaying: false);
    await tester.pump();
    expect(finished, 1);

    controller.value = controller.value.copyWith();
    await tester.pump(const Duration(seconds: 10));
    expect(finished, 1);
  });

  testWidgets('a clip that stops a few frames short of its duration counts',
      (tester) async {
    final controller = _FakeController();
    var finished = 0;
    await _pump(tester, controller, () => finished++);
    controller.value = controller.value.copyWith(
        position: const Duration(milliseconds: 4420), isPlaying: false);
    await tester.pump();
    expect(finished, 1);
  });

  testWidgets(
      'a player that fails to initialise hands over at once (static splash '
      'takes over, no added delay)', (tester) async {
    var finished = 0;
    await _pump(tester, _FakeController(failInit: true), () => finished++);
    expect(finished, 1);
  });

  testWidgets('a stalled player is cut off by the guard timer', (tester) async {
    var finished = 0;
    await _pump(tester, _FakeController(hangInit: true), () => finished++,
        maxDuration: const Duration(seconds: 3));
    expect(finished, 0);
    await tester.pump(const Duration(seconds: 3));
    expect(finished, 1);
  });
}
