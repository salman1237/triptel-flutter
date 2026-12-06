import 'package:flutter/material.dart';
import '../theme/tokens.dart';

/// FR-R02: the screenbook's spot illustrations (traveller, robot, shield,
/// phone…), composed in code: a main icon on layered soft blobs with a few
/// accent sparkles. The PDF's own art is ~220 px per screen and unusable,
/// and Design_System.md §6 forbids third-party art. Purely decorative —
/// excluded from semantics.
class SpotIllustration extends StatelessWidget {
  const SpotIllustration({
    super.key,
    required this.icon,
    this.accent = AppColors.primary,
    this.secondaryIcon,
    this.size = 160,
  });

  final IconData icon;
  final Color accent;

  /// A smaller icon floating top-right (e.g. a plane over a traveller).
  final IconData? secondaryIcon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = size;
    return ExcludeSemantics(
      child: SizedBox(
        width: s * 1.5,
        height: s,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              left: s * 0.1,
              bottom: s * 0.08,
              child: _blob(s * 0.62, AppColors.lilac100),
            ),
            Positioned(
              right: s * 0.12,
              top: s * 0.1,
              child: _blob(s * 0.5, AppColors.lilac200.withValues(alpha: 0.6)),
            ),
            Container(
              width: s * 0.66,
              height: s * 0.66,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [accent, Color.lerp(accent, AppColors.sky, 0.45)!],
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.28),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Icon(icon, size: s * 0.34, color: AppColors.surface),
            ),
            if (secondaryIcon != null)
              Positioned(
                right: s * 0.08,
                top: s * 0.02,
                child: Transform.rotate(
                  angle: -0.35,
                  child:
                      Icon(secondaryIcon, size: s * 0.26, color: AppColors.sky),
                ),
              ),
            Positioned(
                left: s * 0.18,
                top: s * 0.12,
                child: _dot(8, AppColors.warning)),
            Positioned(
                right: s * 0.2,
                bottom: s * 0.14,
                child: _dot(10, AppColors.promo.withValues(alpha: 0.7))),
            Positioned(
                left: s * 0.08, top: s * 0.52, child: _dot(6, AppColors.sky)),
          ],
        ),
      ),
    );
  }

  Widget _blob(double d, Color color) => Container(
        width: d,
        height: d,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(d * 0.42),
        ),
      );

  Widget _dot(double d, Color color) => Container(
        width: d,
        height: d,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}
