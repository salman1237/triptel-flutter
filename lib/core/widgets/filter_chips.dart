import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// FR-R02: the screenbook's tab/filter row (p03/p06/p11/p19/p21) — a
/// horizontally scrolling row of pills; the selected one is filled
/// `primary` with a white label, the rest are white with a `line` border.
/// Each chip is keyed `filter-chip-<label>`.
class FilterChips extends StatelessWidget {
  const FilterChips({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
  });

  final List<String> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: padding,
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final selected = i == selectedIndex;
          return Semantics(
            selected: selected,
            button: true,
            child: InkWell(
              key: ValueKey('filter-chip-${options[i]}'),
              borderRadius: BorderRadius.circular(AppRadius.pill),
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: selected ? AppColors.primary : AppColors.line,
                  ),
                ),
                child: Text(
                  options[i],
                  style: AppTypography.label(
                    color: selected ? AppColors.surface : AppColors.ink,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
