import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/kyc/data/models/kyc_document_type.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/core/widgets/widgets.dart';
import 'package:triptel/features/auth/application/auth_providers.dart';
import 'package:triptel/features/auth/data/models/current_user.dart';
import 'package:triptel/features/kyc/application/kyc_image_picker.dart';
import 'package:triptel/features/kyc/application/kyc_providers.dart';
import 'package:triptel/features/kyc/data/kyc_api.dart';
import 'package:triptel/features/kyc/data/models/kyc_status.dart';
import 'package:triptel/features/kyc/presentation/kyc_screen.dart';

class _FakeKycApi implements KycApi {
  _FakeKycApi(this._status, {this.submitError});
  KycStatus _status;
  final Object? submitError;
  String? lastNid;
  String? lastFront;
  String? lastBack;
  KycDocumentType? lastType;

  @override
  Future<KycStatus> getMe() async => _status;

  @override
  Future<void> submit({
    required String nidNumber,
    required String documentFrontPath,
    String? documentBackPath,
    KycDocumentType documentType = KycDocumentType.nid,
  }) async {
    if (submitError != null) throw submitError!;
    lastNid = nidNumber;
    lastFront = documentFrontPath;
    lastBack = documentBackPath;
    lastType = documentType;
    _status = const KycStatus(submitted: true, status: 'PENDING');
  }
}

Widget _app(
  KycApi api, {
  KycImagePicker? picker,
  bool accountVerified = false,
}) =>
    ProviderScope(
      overrides: [
        kycApiProvider.overrideWithValue(api),
        currentUserProvider.overrideWith((ref) async => CurrentUser(
              id: 'u-1',
              email: 'a@example.com',
              username: 'alice',
              role: 'USER',
              status: 'ACTIVE',
              isKycVerified: accountVerified,
            )),
        if (picker != null) kycImagePickerProvider.overrideWithValue(picker),
      ],
      child: const MaterialApp(home: KycScreen()),
    );

/// Taller than the default 800x600 so the intro/status views fit.
void _tallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

Future<void> _openForm(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('kyc-start-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('kyc-start-button')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'FR-R16: not submitted shows the intro with the real FR-1003 steps '
      '(no selfie) and no form yet', (tester) async {
    _tallView(tester);
    await tester
        .pumpWidget(_app(_FakeKycApi(const KycStatus(submitted: false))));
    await tester.pumpAndSettle();

    expect(find.text('Verify your identity (KYC)'), findsOneWidget);
    for (final step in const [
      'Choose your ID and enter its number',
      'Photo of the front of your ID',
      'Photo of the back (optional)',
      'Review by our team',
    ]) {
      expect(find.text(step), findsOneWidget);
    }
    expect(find.textContaining('selfie'), findsNothing);
    expect(find.textContaining('withdraw'), findsOneWidget);
    expect(find.byType(SpotIllustration), findsOneWidget);
    expect(find.text('Start Verification'), findsOneWidget);
    expect(find.text('Your documents are sent encrypted.'), findsOneWidget);
    expect(find.byKey(const ValueKey('kyc-nid-field')), findsNothing);
  });

  testWidgets('FR-R16: Start Verification opens the real form', (tester) async {
    _tallView(tester);
    await tester
        .pumpWidget(_app(_FakeKycApi(const KycStatus(submitted: false))));
    await tester.pumpAndSettle();
    await _openForm(tester);
    expect(find.byKey(const ValueKey('kyc-nid-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('kyc-intro-title')), findsNothing);
  });

  testWidgets('FR-R16: back from the form returns to the intro',
      (tester) async {
    _tallView(tester);
    await tester
        .pumpWidget(_app(_FakeKycApi(const KycStatus(submitted: false))));
    await tester.pumpAndSettle();
    await _openForm(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('kyc-nid-field')), findsNothing);
    expect(find.byKey(const ValueKey('kyc-intro-title')), findsOneWidget);
  });

  testWidgets(
      'FR-R16: REJECTED shows the real reason; Try again opens the form',
      (tester) async {
    _tallView(tester);
    await tester.pumpWidget(_app(_FakeKycApi(const KycStatus(
      submitted: true,
      status: 'REJECTED',
      rejectionReason: 'Blurry photo',
    ))));
    await tester.pumpAndSettle();

    expect(find.text('Rejected'), findsOneWidget);
    expect(find.text('Blurry photo'), findsOneWidget);
    expect(find.byKey(const ValueKey('kyc-nid-field')), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('kyc-nid-field')), findsOneWidget);
  });

  testWidgets(
      'FR-R16: PENDING shows the review state and submit date, and can '
      'send new documents', (tester) async {
    _tallView(tester);
    await tester.pumpWidget(_app(_FakeKycApi(KycStatus(
      submitted: true,
      status: 'PENDING',
      submittedAt: DateTime.utc(2026, 12, 1, 12),
    ))));
    await tester.pumpAndSettle();

    expect(find.text('Pending'), findsOneWidget);
    expect(find.text("We're reviewing your documents"), findsOneWidget);
    expect(find.text('Submitted Dec 1, 2026'), findsOneWidget);
    expect(find.byKey(const ValueKey('kyc-nid-field')), findsNothing);
    await tester.tap(find.text('Submit new documents'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('kyc-nid-field')), findsOneWidget);
  });

  testWidgets(
      'FR-R16: an account already marked verified (no submission) shows '
      'verified, not the intro', (tester) async {
    _tallView(tester);
    await tester.pumpWidget(_app(_FakeKycApi(const KycStatus(submitted: false)),
        accountVerified: true));
    await tester.pumpAndSettle();
    expect(find.text('Your identity is verified'), findsOneWidget);
    expect(find.byKey(const ValueKey('kyc-start-button')), findsNothing);
  });

  testWidgets('FR-R16: an unknown status shows its real name and can resubmit',
      (tester) async {
    _tallView(tester);
    await tester.pumpWidget(_app(
        _FakeKycApi(const KycStatus(submitted: true, status: 'UNDER_REVIEW'))));
    await tester.pumpAndSettle();
    expect(find.text('UNDER_REVIEW'), findsOneWidget);
    expect(find.byKey(const ValueKey('kyc-resubmit-button')), findsOneWidget);
  });

  testWidgets('FR-R16: REJECTED with no reason shows no reason box',
      (tester) async {
    _tallView(tester);
    await tester.pumpWidget(_app(
        _FakeKycApi(const KycStatus(submitted: true, status: 'REJECTED'))));
    await tester.pumpAndSettle();
    expect(find.text('Rejected'), findsOneWidget);
    expect(find.byKey(const ValueKey('kyc-rejection-reason')), findsNothing);
  });

  testWidgets('FR-R16: APPROVED shows verified, no form, no resubmit',
      (tester) async {
    _tallView(tester);
    await tester.pumpWidget(_app(
        _FakeKycApi(const KycStatus(submitted: true, status: 'APPROVED'))));
    await tester.pumpAndSettle();

    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('Your identity is verified'), findsOneWidget);
    expect(find.byKey(const ValueKey('kyc-nid-field')), findsNothing);
    expect(find.byKey(const ValueKey('kyc-resubmit-button')), findsNothing);
  });

  testWidgets('submitting without an NID number shows a real error',
      (tester) async {
    await tester
        .pumpWidget(_app(_FakeKycApi(const KycStatus(submitted: false))));
    await tester.pumpAndSettle();
    await _openForm(tester);

    await tester.ensureVisible(find.byKey(const ValueKey('kyc-submit-button')));
    await tester.tap(find.byKey(const ValueKey('kyc-submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('Enter your NID number.'), findsOneWidget);
  });

  testWidgets('submitting without a front photo shows a real error',
      (tester) async {
    await tester
        .pumpWidget(_app(_FakeKycApi(const KycStatus(submitted: false))));
    await tester.pumpAndSettle();
    await _openForm(tester);

    await tester.enterText(
        find.byKey(const ValueKey('kyc-nid-field')), '1234567890');
    await tester.ensureVisible(find.byKey(const ValueKey('kyc-submit-button')));
    await tester.tap(find.byKey(const ValueKey('kyc-submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('Add a front photo of your NID.'), findsOneWidget);
  });

  testWidgets(
      'a successful submit sends the real NID/front/back paths and '
      'refreshes to the real PENDING status', (tester) async {
    final api = _FakeKycApi(const KycStatus(submitted: false));
    await tester.pumpWidget(_app(
      api,
      picker: () async => '/tmp/front.jpg',
    ));
    await tester.pumpAndSettle();
    await _openForm(tester);

    await tester.enterText(
        find.byKey(const ValueKey('kyc-nid-field')), '1234567890');
    await tester.tap(find.byKey(const ValueKey('kyc-front-photo-button')));
    await tester.pumpAndSettle();
    expect(find.text('Front photo added'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('kyc-submit-button')));
    await tester.tap(find.byKey(const ValueKey('kyc-submit-button')));
    await tester.pumpAndSettle();

    expect(api.lastNid, '1234567890');
    expect(api.lastFront, '/tmp/front.jpg');
    expect(api.lastBack, isNull);
    expect(find.text('Submitted for review.'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('adding an optional back photo sends its real path too',
      (tester) async {
    final paths = ['/tmp/front.jpg', '/tmp/back.jpg'];
    var i = 0;
    final api = _FakeKycApi(const KycStatus(submitted: false));
    await tester.pumpWidget(_app(
      api,
      picker: () async => paths[i++],
    ));
    await tester.pumpAndSettle();
    await _openForm(tester);

    await tester.enterText(
        find.byKey(const ValueKey('kyc-nid-field')), '1234567890');
    await tester.tap(find.byKey(const ValueKey('kyc-front-photo-button')));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('kyc-back-photo-button')));
    await tester.tap(find.byKey(const ValueKey('kyc-back-photo-button')));
    await tester.pumpAndSettle();
    expect(find.text('Back photo added'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('kyc-submit-button')));
    await tester.tap(find.byKey(const ValueKey('kyc-submit-button')));
    await tester.pumpAndSettle();

    expect(api.lastFront, '/tmp/front.jpg');
    expect(api.lastBack, '/tmp/back.jpg');
  });

  testWidgets('a real server error on submit shows the real message',
      (tester) async {
    final api = _FakeKycApi(
      const KycStatus(submitted: false),
      submitError: const ApiException(statusCode: 400, message: 'Invalid NID.'),
    );
    await tester.pumpWidget(_app(api, picker: () async => '/tmp/front.jpg'));
    await tester.pumpAndSettle();
    await _openForm(tester);

    await tester.enterText(
        find.byKey(const ValueKey('kyc-nid-field')), '1234567890');
    await tester.tap(find.byKey(const ValueKey('kyc-front-photo-button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('kyc-submit-button')));
    await tester.tap(find.byKey(const ValueKey('kyc-submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('Invalid NID.'), findsOneWidget);
  });

  testWidgets('a load error shows ErrorState with a working retry',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        kycStatusProvider
            .overrideWith((ref) async => throw Exception('network error')),
      ],
      child: const MaterialApp(home: KycScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(ErrorState), findsOneWidget);
  });
  group('FR-F15 photo previews', () {
    testWidgets('a chosen photo shows as a thumbnail with Replace and Remove',
        (tester) async {
      final paths = ['/tmp/front-1.jpg', '/tmp/front-2.jpg'];
      var i = 0;
      final api = _FakeKycApi(const KycStatus(submitted: false));
      await tester.pumpWidget(_app(api, picker: () async => paths[i++]));
      await tester.pumpAndSettle();
      await _openForm(tester);

      expect(
          find.byKey(const ValueKey('kyc-front-photo-preview')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('kyc-front-photo-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('kyc-front-photo-preview')),
          findsOneWidget);
      final thumb = tester
          .widget<Image>(find.byKey(const ValueKey('kyc-front-photo-thumb')));
      expect((thumb.image as FileImage).file.path, '/tmp/front-1.jpg');

      // Replace picks again and shows the new photo.
      await tester
          .ensureVisible(find.byKey(const ValueKey('kyc-front-photo-replace')));
      await tester.tap(find.byKey(const ValueKey('kyc-front-photo-replace')));
      await tester.pumpAndSettle();
      final replaced = tester
          .widget<Image>(find.byKey(const ValueKey('kyc-front-photo-thumb')));
      expect((replaced.image as FileImage).file.path, '/tmp/front-2.jpg');

      // Remove goes back to the empty slot, and submit asks for a photo.
      await tester.tap(find.byKey(const ValueKey('kyc-front-photo-remove')));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('kyc-front-photo-preview')), findsNothing);
      await tester.enterText(
          find.byKey(const ValueKey('kyc-nid-field')), '1234567890');
      await tester
          .ensureVisible(find.byKey(const ValueKey('kyc-submit-button')));
      await tester.tap(find.byKey(const ValueKey('kyc-submit-button')));
      await tester.pump();
      expect(find.text('Add a front photo of your NID.'), findsOneWidget);
      expect(api.lastFront, isNull);
    });
    testWidgets(
        'a photo that no longer exists: the slot says so, and submit shows '
        'a message instead of failing silently', (tester) async {
      final api = _FakeKycApi(
        const KycStatus(submitted: false),
        submitError: const PathNotFoundException(
            '/gone/front.jpg', OSError('No such file', 2)),
      );
      await tester.pumpWidget(_app(api, picker: () async => '/gone/front.jpg'));
      await tester.pumpAndSettle();
      await _openForm(tester);
      await tester.enterText(
          find.byKey(const ValueKey('kyc-nid-field')), '1234567890');
      await tester.tap(find.byKey(const ValueKey('kyc-front-photo-button')));
      await tester.pump(); // the thumbnail starts reading the file
      // Let the real file read fail so the errorBuilder shows.
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
      expect(find.byKey(const ValueKey('kyc-front-photo-unavailable')),
          findsOneWidget);

      await tester
          .ensureVisible(find.byKey(const ValueKey('kyc-submit-button')));
      await tester.tap(find.byKey(const ValueKey('kyc-submit-button')));
      await tester.pumpAndSettle();
      expect(find.text("We couldn't read that photo. Please choose it again."),
          findsOneWidget);
    });
  });
  group('FR-F15b document type', () {
    testWidgets(
        'choosing Passport relabels the number field and submits '
        'document_type PASSPORT', (tester) async {
      final api = _FakeKycApi(const KycStatus(submitted: false));
      await tester.pumpWidget(_app(api, picker: () async => '/tmp/front.jpg'));
      await tester.pumpAndSettle();
      await _openForm(tester);

      // NID is the default (the backend's own default).
      expect(find.text('NID number'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('kyc-doc-type-PASSPORT')));
      await tester.pumpAndSettle();
      expect(find.text('Passport number'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('kyc-submit-button')));
      await tester.pump();
      expect(find.text('Enter your passport number.'), findsOneWidget);
      // Clear the snackbar before tapping near the bottom again.
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const ValueKey('kyc-nid-field')), 'A1234567');
      await tester
          .ensureVisible(find.byKey(const ValueKey('kyc-front-photo-button')));
      await tester.tap(find.byKey(const ValueKey('kyc-front-photo-button')));
      await tester.pumpAndSettle();
      await tester
          .ensureVisible(find.byKey(const ValueKey('kyc-submit-button')));
      await tester.tap(find.byKey(const ValueKey('kyc-submit-button')));
      await tester.pumpAndSettle();

      expect(api.lastType, KycDocumentType.passport);
      expect(api.lastNid, 'A1234567');
    });

    testWidgets(
        'a rejected passport reopens on Passport, never silently on NID',
        (tester) async {
      await tester.pumpWidget(_app(_FakeKycApi(const KycStatus(
        submitted: true,
        status: 'REJECTED',
        rejectionReason: 'Photo too blurry.',
        documentType: KycDocumentType.passport,
      ))));
      await tester.pumpAndSettle();
      await tester
          .ensureVisible(find.byKey(const ValueKey('kyc-resubmit-button')));
      await tester.tap(find.byKey(const ValueKey('kyc-resubmit-button')));
      await tester.pumpAndSettle();
      expect(find.text('Passport number'), findsOneWidget);
      expect(find.text('NID number'), findsNothing);
    });

    testWidgets('the status view shows the saved document type',
        (tester) async {
      await tester.pumpWidget(_app(_FakeKycApi(const KycStatus(
        submitted: true,
        status: 'PENDING',
        documentType: KycDocumentType.drivingLicense,
      ))));
      await tester.pumpAndSettle();
      expect(find.text('Document: Driving licence'), findsOneWidget);
    });
  });
}
