import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/widgets/status_chip.dart';
import 'package:triptel/features/esims/application/esim_card_shape.dart';
import 'package:triptel/features/esims/data/models/my_esim.dart';

MyEsim _esim({
  double dataAmountGb = 1,
  bool isUnlimited = false,
  int validityDays = 7,
  String status = 'RELEASED',
  DateTime? activatedAt,
  DateTime? expiresAt,
  bool isBeneficiary = false,
}) =>
    MyEsim(
      id: 'esim-1',
      orderNo: 'ORD-TEST-1',
      productTitle: 'Test Plan',
      dataAmountGb: dataAmountGb,
      isUnlimited: isUnlimited,
      validityDays: validityDays,
      iccid: '',
      lpaString: '',
      qrCodeData: '',
      smdpAddress: '',
      status: status,
      isMockFallback: false,
      createdAt: DateTime.utc(2026, 1, 1),
      activatedAt: activatedAt,
      expiresAt: expiresAt,
      isBeneficiary: isBeneficiary,
    );

void main() {
  group('esimDataLabel', () {
    test('unlimited', () {
      expect(esimDataLabel(_esim(isUnlimited: true)), 'Unlimited');
    });

    test('below 1GB shows MB', () {
      expect(esimDataLabel(_esim(dataAmountGb: 0.1)), '100 MB');
    });

    test('1GB and above shows GB, trimmed', () {
      expect(esimDataLabel(_esim(dataAmountGb: 3)), '3 GB');
      expect(esimDataLabel(_esim(dataAmountGb: 1.5)), '1.5 GB');
    });
  });

  group('esimValidityLabel', () {
    test('not yet installed', () {
      expect(esimValidityLabel(_esim(activatedAt: null)),
          'Validity starts on install');
    });

    test('activated with an expiry date', () {
      expect(
          esimValidityLabel(_esim(
            activatedAt: DateTime.utc(2026, 11, 11),
            expiresAt: DateTime.utc(2026, 12, 2),
          )),
          'Expires Dec 2, 2026');
    });

    test('activated with no expiry falls back to validity days', () {
      expect(
          esimValidityLabel(_esim(
            activatedAt: DateTime.utc(2026, 11, 11),
            expiresAt: null,
            validityDays: 7,
          )),
          '7-day validity');
    });
  });

  group('esimOwnershipLabel', () {
    test('beneficiary -> bought for me', () {
      expect(esimOwnershipLabel(_esim(isBeneficiary: true)), 'Bought for me');
    });

    test('buyer -> bought by me', () {
      expect(esimOwnershipLabel(_esim(isBeneficiary: false)), 'Bought by me');
    });
  });

  group('esimStatusChip', () {
    test('maps known statuses to the documented tones', () {
      expect(esimStatusChip('ACTIVE').tone, StatusTone.success);
      expect(esimStatusChip('INSTALLED').tone, StatusTone.success);
      expect(esimStatusChip('RELEASED').tone, StatusTone.info);
      expect(esimStatusChip('ALLOCATED').tone, StatusTone.warning);
      expect(esimStatusChip('SUSPENDED').tone, StatusTone.danger);
      expect(esimStatusChip('REVOKED').tone, StatusTone.danger);
      expect(esimStatusChip('CANCELLED').tone, StatusTone.danger);
      expect(esimStatusChip('EXPIRED').tone, StatusTone.danger);
    });

    test(
        'RELEASED says "Ready to install", never "Not installed" -- this '
        "list's own status field doesn't reliably track real install "
        'state (confirmed live against the beta backend)', () {
      expect(esimStatusChip('RELEASED').label, 'Ready to install');
    });

    test('unknown status falls back to a warning chip with the raw label', () {
      final chip = esimStatusChip('SOMETHING_NEW');
      expect(chip.label, 'SOMETHING_NEW');
      expect(chip.tone, StatusTone.warning);
    });
  });

  group('FR-R09', () {
    final now = DateTime.utc(2026, 12, 7, 12);

    test('esimBucket: dates win; ended statuses are Expired', () {
      expect(esimBucket(_esim(), now), EsimBucket.upcoming);
      // A stale RELEASED with a real activated_at is Active (FR-201b).
      expect(
          esimBucket(
              _esim(
                  activatedAt: DateTime.utc(2026, 12, 1),
                  expiresAt: DateTime.utc(2026, 12, 20)),
              now),
          EsimBucket.active);
      expect(esimBucket(_esim(status: 'ACTIVE'), now), EsimBucket.active);
      expect(
          esimBucket(
              _esim(
                  activatedAt: DateTime.utc(2026, 11, 1),
                  expiresAt: DateTime.utc(2026, 11, 8)),
              now),
          EsimBucket.expired);
      expect(esimBucket(_esim(status: 'REVOKED'), now), EsimBucket.expired);
    });

    test('esimBucketChip keeps Suspended/Revoked/Cancelled labels', () {
      expect(esimBucketChip(_esim(), now).label, 'Upcoming');
      expect(esimBucketChip(_esim(status: 'ACTIVE'), now).tone,
          StatusTone.success);
      expect(esimBucketChip(_esim(status: 'REVOKED'), now).label, 'Revoked');
      expect(
          esimBucketChip(_esim(status: 'SUSPENDED'), now).label, 'Suspended');
    });

    test('esimFooterLabel uses only real fields', () {
      expect(esimFooterLabel(_esim(), now), 'Ready to install');
      expect(esimFooterLabel(_esim(status: 'ALLOCATED'), now),
          'Preparing your eSIM');
      expect(
          esimFooterLabel(
              _esim(
                  activatedAt: DateTime.utc(2026, 12, 1),
                  expiresAt: DateTime.utc(2026, 12, 17, 12)),
              now),
          '10 days left');
      expect(
          esimFooterLabel(
              _esim(
                  activatedAt: DateTime.utc(2026, 12, 1),
                  expiresAt: DateTime.utc(2026, 12, 7, 20)),
              now),
          'Expires today');
      expect(
          esimFooterLabel(
              _esim(
                  activatedAt: DateTime.utc(2026, 11, 1),
                  expiresAt: DateTime.utc(2026, 11, 8, 12)),
              now),
          startsWith('Expired on '));
    });

    test('esimDestination: longest catalog-name prefix, word-bounded', () {
      const names = ['Japan', 'Asia', 'Asia (12 areas)', 'Oman'];
      String? match(String title) => esimDestination(title, names, (n) => n);
      expect(match('Japan 1GB 7Days (IIJ)'), 'Japan');
      expect(match('Asia (12 areas) 3GB 30Days'), 'Asia (12 areas)');
      expect(match('Asia-20 5GB'), 'Asia');
      expect(match('Omanland 1GB'), isNull); // not a word boundary
      expect(match('Global139 10GB'), isNull);
    });
  });

  group('FR-R09 review fixes', () {
    final now = DateTime.utc(2026, 12, 7, 12);
    MyEsim started(DateTime expires) =>
        _esim(activatedAt: DateTime.utc(2026, 12, 1), expiresAt: expires);

    test('days left matches the detail screen (rounded down)', () {
      // 9 days 12 hours: 9, same as FR-403's validityCountdownLabel.
      expect(esimFooterLabel(started(DateTime.utc(2026, 12, 17)), now),
          '9 days left');
      // Exactly 24 hours: "1 day left", not "less than a day".
      expect(esimFooterLabel(started(DateTime.utc(2026, 12, 8, 12)), now),
          '1 day left');
    });

    test('SUSPENDED is in no tab, and never says "Ready to install"', () {
      final e = _esim(status: 'SUSPENDED');
      expect(esimBucket(e, now), isNull);
      expect(esimBucketChip(e, now).label, 'Suspended');
      expect(esimFooterLabel(e, now), isNot('Ready to install'));
      expect(esimFooterLabel(e, now), startsWith('Suspended'));
    });

    test('INSTALLED is Active but keeps its own chip; no contradicting footer',
        () {
      final e = _esim(status: 'INSTALLED');
      expect(esimBucket(e, now), EsimBucket.active);
      expect(esimBucketChip(e, now).label, 'Installed');
      expect(esimFooterLabel(e, now), '7-day validity');
      expect(esimFooterLabel(_esim(status: 'ACTIVE'), now), '7-day validity');
    });

    test('CANCELLED is Expired; expiry exactly now is Expired', () {
      expect(esimBucket(_esim(status: 'CANCELLED'), now), EsimBucket.expired);
      expect(esimBucket(started(now), now), EsimBucket.expired);
      expect(esimBucket(started(now.add(const Duration(minutes: 1))), now),
          EsimBucket.active);
    });

    test('an unknown status is in no tab and shows its own label', () {
      final e = _esim(status: 'MIGRATING');
      expect(esimBucket(e, now), isNull);
      expect(esimBucketChip(e, now).label, 'MIGRATING');
      expect(esimFooterLabel(e, now), 'MIGRATING');
    });
  });
}
