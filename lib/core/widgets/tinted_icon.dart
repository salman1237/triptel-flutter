import 'package:flutter/material.dart';
import '../theme/tokens.dart';

/// FR-R02: an icon in a rounded square tinted with its accent at 12 % —
/// the building block of `IconTileRow`, `CategoryTile` and the screenbook's
/// list rows (Design_System.md §7).
class TintedIcon extends StatelessWidget {
  const TintedIcon({
    super.key,
    required this.icon,
    this.accent = AppColors.primary,
    this.size = 44,
    this.semanticLabel,
  });

  final IconData icon;
  final Color accent;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon,
          color: accent, size: size * 0.5, semanticLabel: semanticLabel),
    );
  }
}
