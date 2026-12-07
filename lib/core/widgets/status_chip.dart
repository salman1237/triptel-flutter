import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

enum StatusTone { success, info, warning, danger }

/// Status chip, Design_System.md §3: Active/Installed success, Not installed sky,
/// Preparing warning, Suspended/Revoked/Cancelled/Expired/Failed danger.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.tone});

  final String label;
  final StatusTone tone;

  Color get _color => switch (tone) {
        StatusTone.success => AppColors.success,
        StatusTone.info => AppColors.sky,
        StatusTone.warning => AppColors.warning,
        StatusTone.danger => AppColors.danger,
      };

  Color get _ink => statusToneInk(tone);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(label, style: AppTypography.caption(color: _ink)),
    );
  }
}

/// Text colour for a [StatusTone] on a light surface or its own 12 % tint:
/// the darker `*Ink` tokens, ≥4.5:1 (tokens.dart).
Color statusToneInk(StatusTone tone) => switch (tone) {
      StatusTone.success => AppColors.successInk,
      StatusTone.info => AppColors.skyInk,
      StatusTone.warning => AppColors.warningInk,
      StatusTone.danger => AppColors.dangerInk,
    };
