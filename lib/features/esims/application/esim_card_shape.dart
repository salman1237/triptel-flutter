import 'package:intl/intl.dart';

import '../../../core/widgets/status_chip.dart';
import '../data/models/my_esim.dart';
import 'esim_usage_shape.dart';

/// FR-402's card data line. `dataAmountGb`/`validityDays` here are the
/// ORIGINAL purchase totals (API.md section 7 -- stale after a top-up;
/// FR-403's `/esims/{id}/status` has the real current totals), so this list
/// view only ever shows the plan as originally bought, never a per-day
/// Day Pass breakdown (this endpoint carries no plan-shape data to detect
/// that with).
String esimDataLabel(MyEsim esim) {
  if (esim.isUnlimited) return 'Unlimited';
  final gb = esim.dataAmountGb;
  if (gb < 1) return '${(gb * 1000).round()} MB';
  final rounded = (gb * 100).round() / 100;
  var text = rounded.toStringAsFixed(2);
  text = text.replaceFirst(RegExp(r'0+$'), '');
  text = text.replaceFirst(RegExp(r'\.$'), '');
  return '$text GB';
}

/// FR-402: "'starts on install' or expiry" -- `activated_at`/`expires_at`
/// stay null until installed (API.md section 7, Rules.md), so that's the
/// only signal used; never a computed countdown (FR-403's job, once this
/// eSIM's real current status is known).
String esimValidityLabel(MyEsim esim) {
  if (esim.activatedAt == null) return 'Validity starts on install';
  final expires = esim.expiresAt;
  if (expires == null) return '${esim.validityDays}-day validity';
  return 'Expires ${DateFormat.yMMMd().format(expires.toLocal())}';
}

/// FR-402: "Bought for me" vs "Bought by me" (`is_beneficiary`).
String esimOwnershipLabel(MyEsim esim) =>
    esim.isBeneficiary ? 'Bought for me' : 'Bought by me';

/// Design_System.md's StatusChip tones: "Active/Installed success, Not
/// installed sky, Preparing warning, Suspended/Revoked/Cancelled/Expired/
/// Failed danger." `RELEASED` deliberately says "Ready to install", not
/// "Not installed": this list's own `status` field doesn't track real
/// install state on this backend (confirmed live -- an eSIM can stay
/// `RELEASED` here even once `GET /esims/{id}/status`'s telemetry
/// `is_installed` is genuinely true), so the chip must not claim to know
/// something it doesn't (Rules.md: "Treat only telemetry `is_installed`
/// as installed"). The real, telemetry-backed label lives on the detail
/// screen (FR-403's `status.label`, sourced from that richer endpoint).
({String label, StatusTone tone}) esimStatusChip(String status) =>
    switch (status) {
      'ACTIVE' => (label: 'Active', tone: StatusTone.success),
      'INSTALLED' => (label: 'Installed', tone: StatusTone.success),
      'RELEASED' => (label: 'Ready to install', tone: StatusTone.info),
      'ALLOCATED' => (label: 'Preparing', tone: StatusTone.warning),
      'SUSPENDED' => (label: 'Suspended', tone: StatusTone.danger),
      'REVOKED' => (label: 'Revoked', tone: StatusTone.danger),
      'CANCELLED' => (label: 'Cancelled', tone: StatusTone.danger),
      'EXPIRED' => (label: 'Expired', tone: StatusTone.danger),
      _ => (label: status, tone: StatusTone.warning),
    };

/// FR-R09's filter tabs (screenbook p06).
enum EsimBucket {
  active('Active'),
  upcoming('Upcoming'),
  expired('Expired');

  const EsimBucket(this.label);
  final String label;
}

const _endedStatuses = {'EXPIRED', 'REVOKED', 'CANCELLED'};

/// Which filter tab an eSIM belongs to; null = "All" only.
/// - Expired: `expires_at` has passed, or the status is EXPIRED/REVOKED/
///   CANCELLED.
/// - Suspended, or a status this app doesn't know: null -- neither "about to
///   start" nor "running" can honestly be claimed.
/// - Active: `activated_at` is set (FR-201b's rule), or the status itself
///   says ACTIVE/INSTALLED. This list's `status` lags only in the RELEASED
///   direction (see [esimStatusChip]), so dates win where they exist.
/// - Upcoming: RELEASED/ALLOCATED and not started -- bought, not installed.
EsimBucket? esimBucket(MyEsim esim, DateTime now) {
  final expires = esim.expiresAt;
  if ((expires != null && !expires.isAfter(now)) ||
      _endedStatuses.contains(esim.status)) {
    return EsimBucket.expired;
  }
  if (esim.status == 'SUSPENDED') return null;
  if (esim.activatedAt != null ||
      esim.status == 'ACTIVE' ||
      esim.status == 'INSTALLED') {
    return EsimBucket.active;
  }
  if (esim.status == 'RELEASED' || esim.status == 'ALLOCATED') {
    return EsimBucket.upcoming;
  }
  return null;
}

/// The card's status chip: the bucket, except where the status says more
/// (Suspended/Revoked/Cancelled, Installed) or isn't bucketed at all -- then
/// FR-402's own status chip.
({String label, StatusTone tone}) esimBucketChip(MyEsim esim, DateTime now) {
  if (const {'SUSPENDED', 'REVOKED', 'CANCELLED', 'INSTALLED'}
      .contains(esim.status)) {
    return esimStatusChip(esim.status);
  }
  return switch (esimBucket(esim, now)) {
    EsimBucket.active => (label: 'Active', tone: StatusTone.success),
    EsimBucket.upcoming => (label: 'Upcoming', tone: StatusTone.info),
    EsimBucket.expired => (label: 'Expired', tone: StatusTone.danger),
    null => esimStatusChip(esim.status),
  };
}

/// The card footer (p06): "Ready to install" / "{n} days left" / "Expired
/// on {date}", only from real fields -- no usage numbers (the list endpoint
/// carries no telemetry). Days left use the detail screen's own rule
/// ([daysLeftLabel]); a state the card can't honestly describe further
/// just repeats its status.
String esimFooterLabel(MyEsim esim, DateTime now) {
  final expires = esim.expiresAt;
  switch (esimBucket(esim, now)) {
    case null:
      return esim.status == 'SUSPENDED'
          ? 'Suspended -- install and top-up are paused'
          : esimStatusChip(esim.status).label;
    case EsimBucket.upcoming:
      return esim.status == 'ALLOCATED'
          ? 'Preparing your eSIM'
          : 'Ready to install';
    case EsimBucket.active:
      if (expires == null) return '${esim.validityDays}-day validity';
      return daysLeftLabel(expires, now);
    case EsimBucket.expired:
      if (expires == null) return esimStatusChip(esim.status).label;
      return 'Expired on ${DateFormat.yMMMd().format(expires.toLocal())}';
  }
}

/// The destination an eSIM was bought for: the real catalog country whose
/// name the product title starts with ("Japan 1GB 7Days (IIJ)" → Japan).
/// The list endpoint carries no country (API.md §7), so this is a lookup
/// against `/catalog/countries`, never a guess -- no match, no flag.
/// Longest match wins ("Asia (12 areas)" over "Asia").
T? esimDestination<T>(
    String productTitle, List<T> countries, String Function(T) nameOf) {
  final title = productTitle.trim().toLowerCase();
  T? best;
  var bestLength = 0;
  for (final c in countries) {
    final name = nameOf(c).trim().toLowerCase();
    if (name.isEmpty || name.length <= bestLength) continue;
    if (!title.startsWith(name)) continue;
    final rest = title.substring(name.length);
    if (rest.isNotEmpty && RegExp(r'^[a-z]').hasMatch(rest)) continue;
    best = c;
    bestLength = name.length;
  }
  return best;
}

/// FR-R10's detail-screen chip: label and tone always agree, and agree with
/// FR-R09's list card for the same eSIM. Lifecycle-ended statuses
/// (SUSPENDED/REVOKED/CANCELLED/EXPIRED) and a passed `expires_at` win;
/// telemetry `is_activated` (or the status itself) makes it "Active";
/// otherwise FR-402's status chip (Ready to install / Preparing /
/// Installed / the raw status). Never telemetry's raw `status_text`.
({String label, StatusTone tone}) esimDetailChip(
    {required String esimStatus,
    required bool isActivated,
    required DateTime? expiresAt,
    required DateTime now}) {
  if (const {'SUSPENDED', 'REVOKED', 'CANCELLED', 'EXPIRED'}
      .contains(esimStatus)) {
    return esimStatusChip(esimStatus);
  }
  if (expiresAt != null && !expiresAt.isAfter(now)) {
    return (label: 'Expired', tone: StatusTone.danger);
  }
  if (isActivated || esimStatus == 'ACTIVE') {
    return (label: 'Active', tone: StatusTone.success);
  }
  return esimStatusChip(esimStatus);
}
