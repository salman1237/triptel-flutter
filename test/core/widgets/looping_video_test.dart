import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/widgets/looping_video.dart';
import 'package:video_player/video_player.dart';

class _FakeController extends VideoPlayerController {
  _FakeController({this.failInit = false}) : super.asset('x.mp4');

  final bool failInit;
  bool played = false;
  bool? looping;
  double? volume;

  @override
  Future<void> initialize() async {
    if (failInit) throw Exception('no decoder');
    value = const VideoPlayerValue(
      duration: Duration(seconds: 10),
      size: Size(1080, 1920),
      isInitialized: true,
    );
  }

  @override
  Future<void> setVolume(double volume) async => this.volume = volume;

  @override
  Future<void> setLooping(bool looping) async => this.looping = looping;

  bool paused = false;

  @override
  Future<void> play() async => played = true;

  @override
  Future<void> pause() async => paused = true;
}

Future<void> _pump(WidgetTester tester, _FakeController c) async {
  await tester.pumpWidget(MaterialApp(
    home: LoopingVideo(
      asset: 'x.mp4',
      fallback: const ColoredBox(key: ValueKey('fb'), color: Colors.black),
      createController: () => c,
    ),
  ));
  await tester.pump();
}

void main() {
  testWidgets('FR-G02: plays muted, looping, covering its box', (tester) async {
    final c = _FakeController();
    await _pump(tester, c);
    expect(c.played, isTrue);
    expect(c.looping, isTrue);
    expect(c.volume, 0);
    final box =
        tester.widget<FittedBox>(find.byKey(const ValueKey('looping-video')));
    expect(box.fit, BoxFit.cover);
    expect(find.byKey(const ValueKey('fb')), findsNothing);
  });

  testWidgets('FR-G02: a clip that cannot play leaves the fallback up',
      (tester) async {
    await _pump(tester, _FakeController(failInit: true));
    expect(find.byKey(const ValueKey('fb')), findsOneWidget);
    expect(find.byKey(const ValueKey('looping-video')), findsNothing);
  });

  testWidgets('FR-G02: pauses while offstage (another tab), resumes after',
      (tester) async {
    final c = _FakeController();
    Widget app(bool enabled) => MaterialApp(
          home: TickerMode(
            enabled: enabled,
            child: LoopingVideo(
              asset: 'x.mp4',
              fallback: const SizedBox(),
              createController: () => c,
            ),
          ),
        );
    await tester.pumpWidget(app(true));
    await tester.pump();
    expect(c.played, isTrue);
    await tester.pumpWidget(app(false));
    expect(c.paused, isTrue);
    c.played = false;
    await tester.pumpWidget(app(true));
    expect(c.played, isTrue);
  });
}
