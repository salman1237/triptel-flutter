import '../../../core/money/money.dart';
import '../data/models/referral_summary.dart';

/// FR-R14 (p12): the subtitle under "Invite friends, earn rewards!", built
/// only from `/referrals/me`'s real per-event referrer amounts (API.md §8)
/// -- never p12's illustrative "$2.00". Null when the API states no
/// positive amount for the referrer, so the line is simply left out.
String? referralTermsLine(
    Map<String, ReferralEvent> events, String Function(Money) money) {
  Money? amount(String key) {
    final e = events[key];
    // A switched-off event is never advertised.
    if (e == null || !e.enabled) return null;
    return e.referrer.eurCents > 0 ? e.referrer : null;
  }

  final joining = amount('JOINING');
  final purchase = amount('FIRST_PURCHASE');
  // Amounts not formatted yet (rate still loading): no half-empty line.
  for (final m in [joining, purchase]) {
    if (m != null && money(m).isEmpty) return null;
  }
  // "when a friend ...", never "for each friend": an admin-only cap can
  // stop referrer payouts and the app can't see it (referral_svc.py).
  // FIRST_PURCHASE pays when that first eSIM is delivered (web copy too).
  if (joining != null && purchase != null) {
    return 'Get ${money(joining)} when a friend joins with your code, and '
        '${money(purchase)} when their first eSIM is delivered.';
  }
  if (purchase != null) {
    return "Get ${money(purchase)} when a friend's first eSIM is delivered.";
  }
  if (joining != null) {
    return 'Get ${money(joining)} when a friend joins with your code.';
  }
  return null;
}
