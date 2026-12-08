import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'pill_button.dart';

/// Bottom-anchored bar: total + optional savings note + pill CTA (checkout).
/// [summaryText] names what the total buys ("1 GB · 7 days", FR-F19), above
/// the total.
class StickyTotalBar extends StatelessWidget {
  const StickyTotalBar({
    super.key,
    required this.totalText,
    required this.ctaLabel,
    this.summaryText,
    this.savingsText,
    this.onPressed,
    this.ctaKey,
  });

  final String totalText;
  final String? summaryText;
  final String ctaLabel;
  final String? savingsText;
  final VoidCallback? onPressed;

  /// Key for the CTA button itself (tests/automation tap it directly).
  final Key? ctaKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        boxShadow: [appCardShadow],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (summaryText != null)
                    Text(summaryText!,
                        key: const ValueKey('sticky-total-summary'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            AppTypography.caption(color: AppColors.inkMuted)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(totalText,
                        key: const ValueKey('sticky-total-text'),
                        maxLines: 1,
                        style: AppTypography.headline()),
                  ),
                  if (savingsText != null)
                    Text(savingsText!,
                        style: AppTypography.caption(color: AppColors.success)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: PillButton(
                  key: ctaKey, label: ctaLabel, onPressed: onPressed),
            ),
          ],
        ),
      ),
    );
  }
}
