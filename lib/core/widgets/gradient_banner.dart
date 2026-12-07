import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// FR-R02: the screenbook's hero banner card (p02 "Global eSIMs for 127+
/// countries") — `primary` → `bannerSky` gradient, bold white title,
/// lighter subtitle, a large decorative icon bottom-right. Callers pass
/// real data only (Rules.md); hide the banner rather than fill it with
/// placeholder copy.
class GradientBanner extends StatelessWidget {
  const GradientBanner({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.flight_takeoff_rounded,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // The shadow sits on an outer box: painted as an Ink decoration it would
    // be clipped to the Material's square bounds (a faint rectangle shows
    // behind the rounded corners).
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: const [appCardShadow],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.primary, AppColors.bannerSky],
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: Stack(
                children: [
                  PositionedDirectional(
                    end: -12,
                    bottom: -18,
                    child: Icon(icon,
                        size: 120,
                        color: AppColors.surface.withValues(alpha: 0.22)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 96, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title,
                            style: AppTypography.headline(
                                color: AppColors.surface)),
                        if (subtitle != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            subtitle!,
                            style: AppTypography.caption(
                                color:
                                    AppColors.surface.withValues(alpha: 0.9)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
