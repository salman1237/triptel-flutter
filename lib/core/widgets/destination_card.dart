import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'flag_avatar.dart';

/// FR-R02: the screenbook's popular-destination card (p02) — flag, name,
/// optional "From {price}". [fromPrice] is an already-formatted real price;
/// leave it null while loading or when unknown, never a placeholder.
class DestinationCard extends StatelessWidget {
  const DestinationCard({
    super.key,
    required this.name,
    this.flagUrl,
    this.fromPrice,
    this.onTap,
    this.width = 112,
  });

  final String name;
  final String? flagUrl;
  final String? fromPrice;
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [appCardShadow],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FlagAvatar(flagUrl: flagUrl, size: 44),
                const SizedBox(height: 10),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label(),
                ),
                const SizedBox(height: 2),
                SizedBox(
                  height: 16,
                  child: fromPrice == null
                      ? null
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'From $fromPrice',
                            maxLines: 1,
                            style: AppTypography.caption(
                                color: AppColors.inkMuted),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
