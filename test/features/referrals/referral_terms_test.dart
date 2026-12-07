import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/money/money.dart';
import 'package:triptel/features/referrals/application/referral_terms.dart';
import 'package:triptel/features/referrals/data/models/referral_summary.dart';

String _eur(Money m) => '€${m.eurValue.toStringAsFixed(2)}';

ReferralEvent _ev(int referrer) => ReferralEvent(
    referrer: Money(referrer), referred: const Money(0), enabled: true);

void main() {
  test('FR-R14: both events -> both real amounts', () {
    expect(
        referralTermsLine(
            {'JOINING': _ev(100), 'FIRST_PURCHASE': _ev(200)}, _eur),
        'Get €1.00 when a friend joins with your code, and €2.00 when their '
        'first eSIM is delivered.');
  });

  test('FR-R14: one event only', () {
    expect(referralTermsLine({'FIRST_PURCHASE': _ev(250)}, _eur),
        "Get €2.50 when a friend's first eSIM is delivered.");
    expect(referralTermsLine({'JOINING': _ev(50)}, _eur),
        'Get €0.50 when a friend joins with your code.');
  });

  test('FR-R14: no positive referrer amount -> no line at all', () {
    expect(referralTermsLine({}, _eur), isNull);
    expect(
        referralTermsLine({'JOINING': _ev(0), 'FIRST_PURCHASE': _ev(0)}, _eur),
        isNull);
  });

  test('FR-R14: a disabled event is never advertised', () {
    const off =
        ReferralEvent(referrer: Money(500), referred: Money(0), enabled: false);
    expect(referralTermsLine({'FIRST_PURCHASE': off}, _eur), isNull);
    expect(
        referralTermsLine({'FIRST_PURCHASE': off, 'JOINING': _ev(100)}, _eur),
        'Get €1.00 when a friend joins with your code.');
  });

  test("FR-R14: no line while amounts can't be formatted yet", () {
    expect(referralTermsLine({'JOINING': _ev(100)}, (_) => ''), isNull);
  });

  test('FR-R14: never promises "each friend" (an admin cap can stop it)', () {
    final line = referralTermsLine(
        {'JOINING': _ev(100), 'FIRST_PURCHASE': _ev(200)}, _eur)!;
    expect(line, isNot(contains('each friend')));
  });
}
