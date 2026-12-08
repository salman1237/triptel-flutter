import '../../../core/format/day_count.dart';
import 'package:intl/intl.dart';

import '../data/models/esim_status.dart';

/// FR-403's usage ring fraction. `usedPct` is a 0-100 percentage from the
/// API; unlimited plans have no allowance at all (Rules.md) -- no ring fill.
double? usageFraction(EsimUsageInfo usage) {
  final pct = usage.usedPct;
  if (usage.isUnlimited || pct == null) return null;
  return (pct / 100).clamp(0, 1);
}

/// The ring's center text: remaining data, or "Unlimited".
String usageCenterText(EsimUsageInfo usage) {
  if (usage.isUnlimited) return 'Unlimited';
  return usage.remainingFormatted;
}

/// FR-403: "validity countdown or 'starts on install' note". A pure
/// function of the validity info and the current time (injected so this
/// stays deterministic in tests) -- never infers activation from any other
/// field (Rules.md).
String validityCountdownLabel(EsimValidityInfo validity, DateTime now) {
  if (validity.activatedAt == null) return 'Validity starts on install';
  final expires = validity.expiresAt;
  if (expires == null) return '${validity.days}-day validity';
  return daysLeftLabel(expires, now);
}

/// The one days-left rule (FR-403's detail screen and FR-R09's list must
/// never disagree): whole days remaining, rounded down.
String daysLeftLabel(DateTime expires, DateTime now) {
  final daysLeft = expires.difference(now).inDays;
  if (daysLeft <= 0) return 'Expires today';
  return daysLeft == 1 ? '1 day left' : '$daysLeft days left';
}

/// FR-403: `telemetry.error` non-null -> "Live usage temporarily
/// unavailable" -- never a hard failure, the server already returned the
/// last good snapshot alongside it.
bool showsTelemetryStaleBanner(EsimTelemetryInfo telemetry) =>
    telemetry.error != null;

/// FR-403: the manual refresh button's 30s cooldown, client-side on top of
/// the server's own per-eSIM rate limit. Pure function of "now" so tests
/// don't depend on real time passing.
Duration refreshCooldownRemaining(
  DateTime? lastRefreshedAt,
  DateTime now, {
  Duration cooldown = const Duration(seconds: 30),
}) {
  if (lastRefreshedAt == null) return Duration.zero;
  final elapsed = now.difference(lastRefreshedAt);
  final remaining = cooldown - elapsed;
  return remaining.isNegative ? Duration.zero : remaining;
}

/// FR-R10 (p07) usage card, all from `/esims/{id}/status`'s own fields:
/// the ring's centre ("30%" over "used") and the side lines ("2.1 GB left"
/// / "of 3 GB", both formatted the same way). Branches on `is_unlimited`
/// only: a fixed plan whose `used_pct` is null (the backend leaves it null
/// when the allowance is unknown) says usage is unavailable -- never
/// "unlimited".
({String centre, String caption}) usageRingLabels(EsimUsageInfo usage) {
  if (usage.isUnlimited) return (centre: 'Unlimited', caption: 'data');
  final pct = usage.usedPct;
  if (pct == null) return (centre: '—', caption: 'usage unavailable');
  // Never "0%" after real use, never "100%" while data remains.
  final shown = pct > 0 && pct < 1
      ? '<1%'
      : pct > 99 && pct < 100
          ? '99%'
          : '${pct.round()}%';
  return (centre: shown, caption: 'used');
}

({String headline, String? detail}) usageSideLabels(EsimUsageInfo usage) {
  if (usage.isUnlimited) {
    return (headline: 'Unlimited data', detail: '${usage.usedFormatted} used');
  }
  final remaining = usage.remainingMb;
  final allowance = usage.allowanceMb;
  final left = remaining != null
      ? formatMegabytes(remaining)
      : usage.remainingFormatted.trim();
  return (
    headline: left.isEmpty ? 'Usage unavailable' : '$left left',
    detail: allowance == null || allowance <= 0
        ? null
        : 'of ${formatMegabytes(allowance)}',
  );
}

/// p07's header line: "3 GB · 15 days" / "Unlimited · 3 days". The plan
/// size is the product's `data_amount_gb` as sold (0.1 → "100 MB", the
/// same rule as FR-R09's list card), not the 1024-based telemetry units.
String planSummaryLine(EsimStatusProduct product) {
  final gb = product.dataAmountGb;
  String data;
  if (product.isUnlimited) {
    data = 'Unlimited';
  } else if (gb < 1) {
    data = '${(gb * 1000).round()} MB';
  } else {
    var text = ((gb * 100).round() / 100).toStringAsFixed(2);
    text =
        text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    data = '$text GB';
  }
  return '$data · ${dayCountLabel(product.validityDays)}';
}

/// "500 MB", "3 GB", "2.5 GB" (1 GB = 1024 MB, the API's own unit).
String formatMegabytes(double mb) {
  if (mb < 1024) return '${mb.round()} MB';
  final gb = mb / 1024;
  var text = gb.toStringAsFixed(gb >= 10 ? 1 : 2);
  text = text.replaceFirst(RegExp(r'0+$'), '');
  text = text.replaceFirst(RegExp(r'\.$'), '');
  return '$text GB';
}

/// p07's validity line: "Dec 20, 2025 – Jan 4, 2026" once activated and
/// the expiry is known; null otherwise (the countdown says the rest).
String? validityRangeLabel(EsimValidityInfo validity) {
  final start = validity.activatedAt;
  final end = validity.expiresAt;
  if (start == null || end == null) return null;
  final f = DateFormat.yMMMd();
  return '${f.format(start.toLocal())} – ${f.format(end.toLocal())}';
}
