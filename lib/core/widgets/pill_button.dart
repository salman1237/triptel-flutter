import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

enum PillButtonVariant { primary, secondary, text }

/// Full-width (by default) pill CTA, Design_System.md §3.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = PillButtonVariant.primary,
    this.fullWidth = true,
    this.leading,
  });

  final String label;
  final VoidCallback? onPressed;
  final PillButtonVariant variant;
  final bool fullWidth;

  /// Optional icon/logo shown before the label (e.g. Google's "G" mark).
  final Widget? leading;

  Widget _labelRow(Color color) {
    // FittedBox rather than letting Text wrap -- a narrow button (e.g.
    // three side-by-side in a Row) shrinks a long label onto one line
    // instead of breaking it mid-word.
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(label, maxLines: 1, style: AppTypography.label(color: color)),
    );
    if (leading == null) return text;
    // FR-F18: Flexible gives the FittedBox a bounded width, so a long
    // label next to an icon scales down instead of overflowing.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [leading!, const SizedBox(width: 10), Flexible(child: text)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget child = switch (variant) {
      // FR-R02 (Design_System.md §7): the screenbook's CTA is a
      // primary -> primaryBright gradient pill; disabled fades it.
      PillButtonVariant.primary => Opacity(
          opacity: onPressed == null ? 0.45 : 1,
          child: DecoratedBox(
            key: const ValueKey('pill-button-gradient'),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.primaryBright],
              ),
              boxShadow: onPressed == null
                  ? null
                  : [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.28),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
            ),
            child: ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: AppColors.surface,
                disabledForegroundColor: AppColors.surface,
                minimumSize: const Size.fromHeight(56),
                shape: const StadiumBorder(),
                elevation: 0,
              ).copyWith(
                overlayColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.pressed)
                      ? AppColors.primaryDeep.withValues(alpha: 0.35)
                      : null,
                ),
              ),
              child: _labelRow(AppColors.surface),
            ),
          ),
        ),
      PillButtonVariant.secondary => OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            minimumSize: const Size.fromHeight(56),
            shape: const StadiumBorder(),
            side: const BorderSide(color: AppColors.lilac200, width: 1.5),
          ),
          child: _labelRow(AppColors.primary),
        ),
      PillButtonVariant.text => TextButton(
          onPressed: onPressed,
          child: _labelRow(AppColors.primary),
        ),
    };

    if (!fullWidth || variant == PillButtonVariant.text) return child;
    return SizedBox(width: double.infinity, child: child);
  }
}
