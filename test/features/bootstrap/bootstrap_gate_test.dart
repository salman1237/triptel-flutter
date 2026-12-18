import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:triptel/features/bootstrap/application/bootstrap_providers.dart';
import 'package:triptel/features/bootstrap/data/models/bootstrap_data.dart';
import 'package:triptel/features/bootstrap/data/models/public_settings.dart';
import 'package:triptel/features/bootstrap/presentation/bootstrap_gate.dart';
import 'package:triptel/features/bootstrap/presentation/maintenance_screen.dart';
import 'package:triptel/features/bootstrap/presentation/splash_screen.dart';

import '../../helpers/welcome_overrides.dart';

const _child = Text('home-content', key: ValueKey('home-content'));

BootstrapData _data({required bool maintenance}) => BootstrapData(
      settings: PublicSettings(
        platformName: 'Triptel',
        maintenanceMode: maintenance,
        defaultCurrency: 'EUR',
        supportEmail: maintenance ? 'support@triptel.co' : null,
      ),
      rates: const [],
      languages: const [],
      fromCache: false,
    );

/// FR-R01: a stand-in for the video splash that finishes when told to.
class _FakeSplash {
  VoidCallback? finish;
  int builds = 0;
  Widget build(VoidCallback onFinished) {
    builds++;
    finish = onFinished;
    return const Text('fake-video-splash', key: ValueKey('fake-video-splash'));
  }
}

Future<_FakeSplash> _pumpGate(
  WidgetTester tester,
  AsyncValue<BootstrapData> state, {
  bool finishSplash = true,
  void Function()? onBootstrapStart,
}) async {
  final splash = _FakeSplash();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...skipWelcome,
        splashBuilderProvider.overrideWithValue(splash.build),
        bootstrapProvider.overrideWith((ref) {
          onBootstrapStart?.call();
          return state.when(
            data: (d) => Future.value(d),
            loading: () => Completer<BootstrapData>().future,
            error: (e, st) => Future<BootstrapData>.error(e, st),
          );
        })
      ],
      child: const MaterialApp(home: BootstrapGate(child: _child)),
    ),
  );
  if (finishSplash) {
    splash.finish!();
    await tester.pump();
  }
  return splash;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('FR-R01: video splash gating', () {
    testWidgets(
        'shows the video splash first, even when bootstrap has already '
        'loaded, and starts bootstrap in parallel', (tester) async {
      var bootstrapStarts = 0;
      await _pumpGate(
        tester,
        AsyncValue.data(_data(maintenance: false)),
        finishSplash: false,
        onBootstrapStart: () => bootstrapStarts++,
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('fake-video-splash')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-content')), findsNothing);
      expect(bootstrapStarts, 1);
    });

    testWidgets(
        'after the clip ends, a still-loading bootstrap shows the static '
        'logo splash -- never the app yet', (tester) async {
      await _pumpGate(tester, const AsyncValue.loading());
      expect(find.byKey(const ValueKey('fake-video-splash')), findsNothing);
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('home-content')), findsNothing);
    });

    testWidgets('clip ended + bootstrap done -> the app', (tester) async {
      final splash = await _pumpGate(
          tester, AsyncValue.data(_data(maintenance: false)),
          finishSplash: false);
      await tester.pump();
      expect(find.byKey(const ValueKey('home-content')), findsNothing);
      splash.finish!();
      await tester.pump();
      expect(find.byKey(const ValueKey('home-content')), findsOneWidget);
      // finishing twice (e.g. a late player event) is harmless
      splash.finish!();
      await tester.pump();
      expect(find.byKey(const ValueKey('home-content')), findsOneWidget);
    });
  });

  testWidgets('shows SplashScreen while bootstrap is loading', (tester) async {
    await _pumpGate(tester, const AsyncValue.loading());
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('home-content')), findsNothing);
  });

  testWidgets('shows MaintenanceScreen when maintenance_mode is true',
      (tester) async {
    await _pumpGate(tester, AsyncValue.data(_data(maintenance: true)));
    await tester.pump();
    await tester.pump();
    expect(find.byType(MaintenanceScreen), findsOneWidget);
    expect(find.text('support@triptel.co'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-content')), findsNothing);
  });

  testWidgets('shows the child when maintenance_mode is false', (tester) async {
    await _pumpGate(tester, AsyncValue.data(_data(maintenance: false)));
    await tester.pump();
    await tester.pump();
    expect(find.byType(MaintenanceScreen), findsNothing);
    expect(find.byKey(const ValueKey('home-content')), findsOneWidget);
  });
}
