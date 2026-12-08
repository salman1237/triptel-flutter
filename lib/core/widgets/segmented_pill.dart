import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Pill-track segmented control, Design_System.md §3. Each segment is a
/// 48 dp-tall button that reports its selected state to screen readers
/// (NFR: tap targets ≥ 48 dp, semantics on controls). [expand] stretches
/// the segments into equal halves/thirds of the full width (p18's
/// iPhone / Android toggle).
class SegmentedPill extends StatelessWidget {
  const SegmentedPill({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    this.expand = false,
    this.icons,
  });

  final List<String> options;

  /// Optional leading icon per segment (same length as [options]).
  final List<IconData>? icons;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.lilac100,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++)
            if (expand) Expanded(child: _segment(i)) else _segment(i),
        ],
      ),
    );
  }

  Widget _segment(int i) {
    final selected = i == selectedIndex;
    return Padding(
      padding: EdgeInsets.only(left: i == 0 ? 0 : 4),
      child: Semantics(
        button: true,
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: GestureDetector(
          key: ValueKey('segmented-pill-${options[i]}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            padding: EdgeInsets.symmetric(horizontal: expand ? 12 : 20),
            decoration: BoxDecoration(
              color: selected ? AppColors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              boxShadow: selected ? const [appCardShadow] : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icons != null) ...[
                  Icon(icons![i],
                      size: 18,
                      color: selected ? AppColors.primary : AppColors.inkMuted),
                  const SizedBox(width: 6),
                ],
                // One line, scaled down when narrow (360 dp at text scale
                // 1.3): never "Unlimi / ted".
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      options[i],
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: AppTypography.label(
                        color:
                            selected ? AppColors.primary : AppColors.inkMuted,
                      ),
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
