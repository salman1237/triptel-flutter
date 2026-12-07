import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/features/esims/application/esim_card_details.dart';
import 'package:triptel/features/esims/data/models/esim_status.dart';
import 'package:triptel/features/esims/data/models/my_esim.dart';

MyEsim _esim({
  DateTime? activatedAt,
  DateTime? expiresAt,
  String status = 'RELEASED',
  int validityDays = 7,
}) =>
    MyEsim(
      id: 'e1',
      orderNo: 'ORD-1',
      productTitle: 'Japan 1GB 7Days',
      dataAmountGb: 1,
      isUnlimited: false,
      validityDays: validityDays,
      iccid: '',
      lpaString: '',
      qrCodeData: '',
      smdpAddress: '',
      status: status,
      isMockFallback: false,
      createdAt: DateTime.utc(2026, 12, 1, 12),
      activatedAt: activatedAt,
      expiresAt: expiresAt,
      isBeneficiary: false,
    );

void main() {
  final now = DateTime.utc(2026, 12, 8, 12);

  test('not installed: never claims an activation or an end date', () {
    final d = esimCardDates(_esim());
    expect(d.bought, 'Dec 1, 2026');
    expect(d.activated, 'Not activated yet');
    expect(d.ends, 'Starts on install');
  });

  test('installed: the real activation and end dates', () {
    final d = esimCardDates(_esim(
      activatedAt: DateTime.utc(2026, 12, 2, 12),
      expiresAt: DateTime.utc(2026, 12, 9, 12),
    ));
    expect(d.activated, 'Dec 2, 2026');
    expect(d.ends, 'Dec 9, 2026');
  });

  test('live status dates win over the (stale after top-up) list dates', () {
    final d = esimCardDates(
      _esim(
        activatedAt: DateTime.utc(2026, 12, 2, 12),
        expiresAt: DateTime.utc(2026, 12, 9, 12),
      ),
      live: EsimValidityInfo(
        days: 14,
        activatedAt: DateTime.utc(2026, 12, 2, 12),
        expiresAt: DateTime.utc(2026, 12, 16, 12),
        note: '',
      ),
    );
    expect(d.ends, 'Dec 16, 2026');
  });

  test('activated with no end date yet says the validity length', () {
    final d = esimCardDates(_esim(activatedAt: DateTime.utc(2026, 12, 2)));
    expect(d.ends, '7-day validity');
  });

  test('data left is fetched for running and upcoming eSIMs only', () {
    expect(esimCardShowsDataLeft(_esim(), now), isTrue); // upcoming
    expect(
        esimCardShowsDataLeft(
            _esim(
                activatedAt: DateTime.utc(2026, 12, 2),
                expiresAt: DateTime.utc(2026, 12, 20)),
            now),
        isTrue);
    expect(
        esimCardShowsDataLeft(
            _esim(
                activatedAt: DateTime.utc(2026, 11, 1),
                expiresAt: DateTime.utc(2026, 11, 8)),
            now),
        isFalse); // expired
    expect(esimCardShowsDataLeft(_esim(status: 'SUSPENDED'), now), isFalse);
  });
}
