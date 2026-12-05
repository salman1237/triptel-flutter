import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/adapter/application/activation_code.dart';
import 'package:triptel/features/adapter/application/ccid_providers.dart';
import 'package:triptel/features/adapter/data/ccid_channel.dart';
import 'package:triptel/features/adapter/data/keep_awake.dart';
import 'package:triptel/features/adapter/presentation/download_profile_screen.dart';

/// FR-L917's own required testing shape ("Tested with a faked engine") --
/// a fake that lets each test control exactly when the download
/// "completes" and what progress events arrive in between, without any
/// real native/network call.
class _FakeCcidChannel implements CcidChannel {
  final progressController = StreamController<String>.broadcast();
  final downloadCompleter = Completer<Map<String, dynamic>>();
  int downloadProfileCalls = 0;
  int cancelDownloadCalls = 0;
  String? lastServerAddress;
  String? lastMatchingId;
  String? lastConfirmationCode;

  @override
  Future<Map<String, dynamic>> downloadProfile(int deviceId,
      String serverAddress, String matchingId, String? confirmationCode) {
    downloadProfileCalls++;
    lastServerAddress = serverAddress;
    lastMatchingId = matchingId;
    lastConfirmationCode = confirmationCode;
    return downloadCompleter.future;
  }

  @override
  Future<void> cancelDownload() async {
    cancelDownloadCalls++;
  }

  @override
  Stream<String> watchDownloadProgress() => progressController.stream;

  @override
  Future<bool> hasUsbHostFeature() => throw UnimplementedError();
  @override
  Stream<List<Map<String, dynamic>>> watchReaders() =>
      throw UnimplementedError();
  @override
  Future<Map<String, dynamic>> requestPermission(int deviceId) =>
      throw UnimplementedError();
  @override
  Future<Map<String, dynamic>> powerOn(int deviceId) =>
      throw UnimplementedError();
  @override
  Future<Map<String, dynamic>> selectIsdR(int deviceId) =>
      throw UnimplementedError();
  @override
  Future<Map<String, dynamic>> readEid(int deviceId) =>
      throw UnimplementedError();
  @override
  Future<Map<String, dynamic>> readEuiccInfo2(int deviceId) =>
      throw UnimplementedError();
  @override
  Future<Map<String, dynamic>> listProfiles(int deviceId) =>
      throw UnimplementedError();
}

class _FakeKeepAwake implements KeepAwake {
  int enableCalls = 0;
  int disableCalls = 0;

  @override
  Future<void> enable() async => enableCalls++;

  @override
  Future<void> disable() async => disableCalls++;
}

const _code = ActivationCode(
  smdpAddress: 'smdp.example.invalid',
  matchingId: 'ABCDEFGH',
);

Widget _app(_FakeCcidChannel channel, _FakeKeepAwake keepAwake) =>
    ProviderScope(
      overrides: [
        ccidChannelProvider.overrideWithValue(channel),
        keepAwakeProvider.overrideWithValue(keepAwake),
      ],
      child: const MaterialApp(
        home: DownloadProfileScreen(deviceId: 2, code: _code),
      ),
    );

void main() {
  group('FR-L917: download profile', () {
    testWidgets(
        'the confirm step shows the masked code and the "uses up the '
        'activation code" warning, no confirmation-code field when not '
        'required', (tester) async {
      final channel = _FakeCcidChannel();
      await tester.pumpWidget(_app(channel, _FakeKeepAwake()));
      await tester.pumpAndSettle();

      expect(find.text(_code.maskedLabel()), findsOneWidget);
      expect(find.byKey(const ValueKey('download-profile-uses-up-warning')),
          findsOneWidget);
      expect(
          find.byKey(
              const ValueKey('download-profile-confirmation-code-field')),
          findsNothing);
      expect(channel.downloadProfileCalls, 0);
    });

    testWidgets('a confirmation-code field appears when the code requires it',
        (tester) async {
      final channel = _FakeCcidChannel();
      const requiringCode = ActivationCode(
        smdpAddress: 'smdp.example.invalid',
        matchingId: 'ABCDEFGH',
        confirmationCodeRequired: true,
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ccidChannelProvider.overrideWithValue(channel),
          keepAwakeProvider.overrideWithValue(_FakeKeepAwake()),
        ],
        child: const MaterialApp(
          home: DownloadProfileScreen(deviceId: 2, code: requiringCode),
        ),
      ));
      await tester.pumpAndSettle();

      expect(
          find.byKey(
              const ValueKey('download-profile-confirmation-code-field')),
          findsOneWidget);
    });

    testWidgets(
        'tapping "Download profile" starts the real call, enables '
        'keep-awake, and shows live progress as the faked engine emits '
        'states', (tester) async {
      final channel = _FakeCcidChannel();
      final keepAwake = _FakeKeepAwake();
      await tester.pumpWidget(_app(channel, keepAwake));
      await tester.pumpAndSettle();

      final confirmButton =
          find.byKey(const ValueKey('download-profile-confirm-button'));
      await tester.ensureVisible(confirmButton);
      await tester.tap(confirmButton);
      await tester.pump();

      expect(channel.downloadProfileCalls, 1);
      expect(channel.lastServerAddress, 'smdp.example.invalid');
      expect(channel.lastMatchingId, 'ABCDEFGH');
      expect(keepAwake.enableCalls, 1);

      channel.progressController.add('gettingChallenge');
      await tester.pump();
      expect(find.text('Preparing the request…'), findsOneWidget);

      channel.progressController.add('authenticatingClient');
      await tester.pump();
      expect(find.text('Authenticating with the server…'), findsOneWidget);
      // Still before the point of no return -- cancel is offered.
      expect(find.byKey(const ValueKey('download-profile-cancel-button')),
          findsOneWidget);

      channel.progressController.add('downloadingProfile');
      await tester.pump();
      expect(find.text('Downloading the profile…'), findsOneWidget);
      // Past the point of no return -- cancel is no longer offered.
      expect(find.byKey(const ValueKey('download-profile-cancel-button')),
          findsNothing);
    });

    testWidgets('tapping Cancel calls the real cancel method', (tester) async {
      final channel = _FakeCcidChannel();
      await tester.pumpWidget(_app(channel, _FakeKeepAwake()));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey('download-profile-confirm-button')));
      await tester.pump();
      channel.progressController.add('authenticatingServer');
      await tester.pump();

      final cancelButton =
          find.byKey(const ValueKey('download-profile-cancel-button'));
      await tester.ensureVisible(cancelButton);
      await tester.tap(cancelButton);
      await tester.pump();

      expect(channel.cancelDownloadCalls, 1);
      expect(find.text('Cancelling…'), findsOneWidget);
    });

    testWidgets(
        'a real successful result shows the installed profile, masked '
        'ICCID, and disables keep-awake', (tester) async {
      final channel = _FakeCcidChannel();
      final keepAwake = _FakeKeepAwake();
      await tester.pumpWidget(_app(channel, keepAwake));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey('download-profile-confirm-button')));
      await tester.pump();

      channel.downloadCompleter.complete(const {
        'outcome': 'success',
        'iccid': '8900000000000000001',
      });
      // Not pumpAndSettle(): the progress step's indeterminate
      // CircularProgressIndicator animates forever while mounted, so
      // pumpAndSettle would never see things "settle" until the
      // pending awaits below flip the state away from it.
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const ValueKey('download-profile-success')),
          findsOneWidget);
      expect(find.text('8900000000000000001'), findsNothing);
      expect(find.textContaining('0001'), findsOneWidget);
      expect(keepAwake.disableCalls, 1);
    });

    testWidgets(
        'a real failed install-stage result shows the mapped plain-'
        'language message, not the raw code', (tester) async {
      final channel = _FakeCcidChannel();
      await tester.pumpWidget(_app(channel, _FakeKeepAwake()));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey('download-profile-confirm-button')));
      await tester.pump();

      channel.downloadCompleter.complete(const {
        'outcome': 'failed',
        'stage': 'installingProfile',
        'subjectIdentifier': '10',
        'message': 'The card rejected the profile.',
      });
      await tester.pump();
      await tester.pump();

      expect(find.textContaining("isn't enough free space"), findsOneWidget);
    });

    testWidgets('a real cancelled result shows a clear, honest message',
        (tester) async {
      final channel = _FakeCcidChannel();
      await tester.pumpWidget(_app(channel, _FakeKeepAwake()));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey('download-profile-confirm-button')));
      await tester.pump();

      channel.downloadCompleter.complete(
          const {'outcome': 'cancelled', 'stage': 'preparingDownload'});
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Cancelled'), findsOneWidget);
    });
  });
}
