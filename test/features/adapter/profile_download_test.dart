import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/adapter/application/profile_download.dart';

void main() {
  group('parseProfileDownloadState', () {
    test('parses every real protocol stage', () {
      expect(parseProfileDownloadState('connecting'),
          ProfileDownloadState.connecting);
      expect(parseProfileDownloadState('gettingChallenge'),
          ProfileDownloadState.gettingChallenge);
      expect(parseProfileDownloadState('initiatingAuthentication'),
          ProfileDownloadState.initiatingAuthentication);
      expect(parseProfileDownloadState('authenticatingServer'),
          ProfileDownloadState.authenticatingServer);
      expect(parseProfileDownloadState('authenticatingClient'),
          ProfileDownloadState.authenticatingClient);
      expect(parseProfileDownloadState('preparingDownload'),
          ProfileDownloadState.preparingDownload);
      expect(parseProfileDownloadState('downloadingProfile'),
          ProfileDownloadState.downloadingProfile);
      expect(parseProfileDownloadState('installingProfile'),
          ProfileDownloadState.installingProfile);
      expect(parseProfileDownloadState('sendingNotification'),
          ProfileDownloadState.sendingNotification);
    });

    test('an unrecognized state maps to unknown, not a crash', () {
      expect(parseProfileDownloadState('somethingNew'),
          ProfileDownloadState.unknown);
    });

    test('a missing state maps to unknown, never null-crashes', () {
      expect(parseProfileDownloadState(null), ProfileDownloadState.unknown);
    });
  });

  group('canCancelDuringState', () {
    test('allows cancelling before and including preparingDownload', () {
      expect(canCancelDuringState(ProfileDownloadState.connecting), isTrue);
      expect(
          canCancelDuringState(ProfileDownloadState.gettingChallenge), isTrue);
      expect(
          canCancelDuringState(ProfileDownloadState.initiatingAuthentication),
          isTrue);
      expect(canCancelDuringState(ProfileDownloadState.authenticatingServer),
          isTrue);
      expect(canCancelDuringState(ProfileDownloadState.authenticatingClient),
          isTrue);
      expect(
          canCancelDuringState(ProfileDownloadState.preparingDownload), isTrue);
    });

    test(
        'forbids cancelling from downloadingProfile onward -- the point '
        'of no return', () {
      expect(canCancelDuringState(ProfileDownloadState.downloadingProfile),
          isFalse);
      expect(canCancelDuringState(ProfileDownloadState.installingProfile),
          isFalse);
      expect(canCancelDuringState(ProfileDownloadState.sendingNotification),
          isFalse);
      expect(canCancelDuringState(ProfileDownloadState.success), isFalse);
      expect(canCancelDuringState(ProfileDownloadState.failed), isFalse);
      expect(canCancelDuringState(ProfileDownloadState.cancelled), isFalse);
    });
  });

  group('ProfileDownloadResult.fromRaw', () {
    test('parses a real successful install', () {
      final result = ProfileDownloadResult.fromRaw({
        'outcome': 'success',
        'iccid': '8900000000000000001',
      });
      expect(result.outcome, ProfileDownloadOutcome.success);
      expect(result.iccid, '8900000000000000001');
    });

    test('parses a cancelled download with its stage', () {
      final result = ProfileDownloadResult.fromRaw({
        'outcome': 'cancelled',
        'stage': 'authenticatingServer',
      });
      expect(result.outcome, ProfileDownloadOutcome.cancelled);
      expect(result.stage, 'authenticatingServer');
    });

    test('parses a failed install-stage result with its reason', () {
      final result = ProfileDownloadResult.fromRaw({
        'outcome': 'failed',
        'stage': 'installingProfile',
        'subjectIdentifier': '10',
        'message': 'The card rejected the profile.',
      });
      expect(result.outcome, ProfileDownloadOutcome.failed);
      expect(result.stage, 'installingProfile');
      expect(result.subjectIdentifier, '10');
    });

    test('an unrecognized outcome maps to unknown, not a crash', () {
      expect(
          ProfileDownloadResult.fromRaw({'outcome': 'something_new'}).outcome,
          ProfileDownloadOutcome.unknown);
    });

    test('a missing outcome field maps to unknown, never null-crashes', () {
      expect(ProfileDownloadResult.fromRaw(const {}).outcome,
          ProfileDownloadOutcome.unknown);
    });
  });

  group('mapDownloadError', () {
    test('a cancelled result explains nothing was consumed', () {
      final message = mapDownloadError(const ProfileDownloadResult(
          outcome: ProfileDownloadOutcome.cancelled));
      expect(message, contains('not'));
      expect(message, contains('Cancelled'));
    });

    test('maps a known install-time error reason (insufficient memory)', () {
      final message = mapDownloadError(const ProfileDownloadResult(
        outcome: ProfileDownloadOutcome.failed,
        stage: 'installingProfile',
        subjectIdentifier: '10',
      ));
      expect(message, contains("isn't enough free space"));
    });

    test('maps a known install-time error reason (ICCID already exists)', () {
      final message = mapDownloadError(const ProfileDownloadResult(
        outcome: ProfileDownloadOutcome.failed,
        stage: 'installingProfile',
        subjectIdentifier: '9',
      ));
      expect(message, contains('already on the card'));
    });

    test(
        'an unrecognized install-time reason falls back to a generic '
        'message with the raw code', () {
      final message = mapDownloadError(const ProfileDownloadResult(
        outcome: ProfileDownloadOutcome.failed,
        stage: 'installingProfile',
        subjectIdentifier: '127',
      ));
      expect(message, contains('127'));
    });

    test('maps a known HTTP transport failure message', () {
      final message = mapDownloadError(const ProfileDownloadResult(
        outcome: ProfileDownloadOutcome.failed,
        stage: 'initiatingAuthentication',
        message: 'HTTP transport failed',
      ));
      expect(message, contains('connection'));
    });

    test('maps a known HTTP status-code error message', () {
      final message = mapDownloadError(const ProfileDownloadResult(
        outcome: ProfileDownloadOutcome.failed,
        stage: 'initiatingAuthentication',
        message: 'HTTP status code error',
      ));
      expect(message, contains('already be used'));
    });

    test(
        'an unrecognized failure falls back to a generic message with '
        'the raw reason code, never showing the raw message verbatim', () {
      final message = mapDownloadError(const ProfileDownloadResult(
        outcome: ProfileDownloadOutcome.failed,
        reasonCode: '8.11.1',
        message: 'some internal lpac diagnostic string',
      ));
      expect(message, contains('8.11.1'));
      expect(message, isNot(contains('internal lpac diagnostic')));
    });

    test(
        'an unrecognized failure with no raw code at all still gives an '
        'honest generic message, never crashes', () {
      final message = mapDownloadError(
          const ProfileDownloadResult(outcome: ProfileDownloadOutcome.failed));
      expect(message, contains("Couldn't download"));
    });
  });
}
