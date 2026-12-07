import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'tinted_icon.dart';

/// FR-R02: icon tile with a label (p02 "Countries · Regional · Global",
/// p15/p25 help topics). [subtitle] turns it into the larger two-line
/// support tile; [stacked] puts its icon above the text, so long words
/// ("compatibility") get the tile's full width at large font scales.
class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    this.accent = AppColors.primary,
    this.onTap,
    this.stacked = false,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final Color accent;
  final VoidCallback? onTap;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final hasSubtitle = subtitle != null;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [appCardShadow],
          ),
          child: hasSubtitle && stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TintedIcon(icon: icon, accent: accent, size: 40),
                    const SizedBox(height: 10),
                    Text(label, style: AppTypography.label(), maxLines: 2),
                    const SizedBox(height: 2),
                    Text(subtitle!,
                        style: AppTypography.caption(color: AppColors.inkMuted),
                        maxLines: 2),
                  ],
                )
              : hasSubtitle
                  ? Row(
                      children: [
                        TintedIcon(icon: icon, accent: accent, size: 40),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(label,
                                  style: AppTypography.label(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis),
                              Text(subtitle!,
                                  style: AppTypography.caption(
                                      color: AppColors.inkMuted),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TintedIcon(icon: icon, accent: accent, size: 48),
                        const SizedBox(height: 8),
                        Text(label,
                            textAlign: TextAlign.center,
                            style: AppTypography.caption(color: AppColors.ink)
                                .copyWith(fontWeight: FontWeight.w600),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
        ),
      ),
    );
  }
}
