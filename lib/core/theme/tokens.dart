import 'package:flutter/widgets.dart';

/// Colour tokens from Design_System.md §1. Features must use these, never raw hex.
class AppColors {
  AppColors._();

  static const primary = Color(0xFF5E3CDA);
  static const primaryDeep = Color(0xFF452C9B);
  static const night = Color(0xFF1B1145);
  static const nightSoft = Color(0xFF2A1A6B);
  static const sky = Color(0xFF3AA0F0);
  static const lilac50 = Color(0xFFF5F2FF);
  static const lilac100 = Color(0xFFEBE5FF);
  static const lilac200 = Color(0xFFD6CCFF);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF16123A);
  static const inkMuted = Color(0xFF6B6790);
  static const line = Color(0xFFE7E4F2);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFE5484D);
  static const promo = Color(0xFFC026D3);

  /// Text on a 12 % tint of the matching status colour (`StatusChip`):
  /// the base colours fall to ~2–3.4:1 there; these clear the 4.5:1 body
  /// bar (NFR accessibility) — success 6.2, warning 4.6, danger 5.5,
  /// sky 6.0.
  static const successInk = Color(0xFF166534);
  static const warningInk = Color(0xFFB45309);
  static const dangerInk = Color(0xFFB91C1C);
  static const skyInk = Color(0xFF1D5F99);

  /// FR-C906: the AI assistant's chat bubble -- a light tint of [sky]
  /// (the same "info" tone `StatusChip`'s AI badge uses), deliberately
  /// distinct from both the staff bubble ([surface]) and the customer's
  /// own ([lilac100]) so an AI reply is never visually mistaken for staff.
  static const aiBubble = Color(0xFFE3F3FE);

  /// FR-R02 (screenbook, Design_System.md §7): the primary CTA's gradient
  /// end (`primary` → `primaryBright`, left → right).
  static const primaryBright = Color(0xFF7B5CFF);

  /// FR-R02: `GradientBanner`'s gradient end (`primary` → `bannerSky`).
  static const bannerSky = Color(0xFF7AC4FF);

  /// FR-R02: the Reward Credit card's warm wash (p10), top-left → bottom-right.
  static const rewardStart = Color(0xFFFFF1DC);
  static const rewardEnd = Color(0xFFFFD9A8);

  /// Gradient pair for `PromoBanner` only (2026-11-17 UI refresh,
  /// Design_System.md §6) — a deeper shade of `warning` for real
  /// promotional offers, never used for status/warning meaning.
  static const offerDeep = Color(0xFFC2720A);
}

/// Shape tokens from Design_System.md §1.
class AppRadius {
  AppRadius._();

  static const card = 24.0;
  static const sheet = 28.0;
  static const pill = 999.0;
  static const input = 999.0;
  static const smallTag = 8.0;

  /// FR-F07: the filled auth fields -- a rounded rect, because a 999 pill
  /// turns into an oval once a label floats or text wraps.
  static const field = 16.0;
}

/// Spacing grid of 4; screen gutter 20.
class AppSpacing {
  AppSpacing._();

  static const unit = 4.0;
  static const gutter = 20.0;

  static double of(int units) => unit * units;
}

const appCardShadow = BoxShadow(
  color: Color(0x142E1778), // rgba(46, 23, 120, 0.08)
  blurRadius: 24,
  offset: Offset(0, 8),
);
