import 'package:intl/intl.dart';

import '../data/models/esim_status.dart';
import '../data/models/my_esim.dart';
import 'esim_card_shape.dart';

/// FR-F13: the My eSIMs card's date rows -- bought, activated, ends.
/// [live] is `/esims/{id}/status`'s validity when it has loaded -- the
/// screen's source of truth after a top-up (Rules.md "Totals come from
/// /esims/{id}/status"), so its dates win when present. Activation is never inferred:
/// no `activated_at` means "Not activated yet" (Rules.md).
({String bought, String activated, String ends}) esimCardDates(
  MyEsim esim, {
  EsimValidityInfo? live,
}) {
  String day(DateTime d) => DateFormat.yMMMd().format(d.toLocal());
  final activatedAt = live?.activatedAt ?? esim.activatedAt;
  final expiresAt = live?.expiresAt ?? esim.expiresAt;
  final days = (live?.days ?? 0) > 0 ? live!.days : esim.validityDays;
  return (
    bought: day(esim.createdAt),
    activated: activatedAt == null ? 'Not activated yet' : day(activatedAt),
    ends: expiresAt != null
        ? day(expiresAt)
        : activatedAt == null
            ? 'Starts on install'
            : '$days-day validity',
  );
}

/// FR-F13: which cards fetch live usage for "data left" -- the running
/// and not-yet-started ones. Expired/ended and suspended eSIMs have no
/// remaining data worth a request each.
bool esimCardShowsDataLeft(MyEsim esim, DateTime now) {
  final bucket = esimBucket(esim, now);
  return bucket == EsimBucket.active || bucket == EsimBucket.upcoming;
}
