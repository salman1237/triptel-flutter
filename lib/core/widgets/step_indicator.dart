import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// FR-R02: numbered stepper (p08 "Prepare · Install · Activate", p18
/// "Install · Activate · Setup · Done"). Steps up to and including
/// [currentIndex] are filled `primary`; later ones are outlined. Each
/// circle is keyed `step-indicator-<i>`.
class StepIndicator extends StatelessWidget {
  const StepIndicator({
    super.key,
    required this.labels,
    required this.currentIndex,
  });

  final List<String> labels;
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 17),
                child: Container(
                  height: 2,
                  color: i <= currentIndex
                      ? AppColors.primary
                      : AppColors.lilac200,
                ),
              ),
            ),
          _Step(
            index: i,
            label: labels[i],
            reached: i <= currentIndex,
            current: i == currentIndex,
          ),
        ],
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.index,
    required this.label,
    required this.reached,
    required this.current,
  });

  final int index;
  final String label;
  final bool reached;
  final bool current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Step ${index + 1}: $label${current ? ', current' : ''}',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            key: ValueKey('step-indicator-$index'),
            duration: const Duration(milliseconds: 250),
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: reached ? AppColors.primary : AppColors.surface,
              border: Border.all(
                color: reached ? AppColors.primary : AppColors.lilac200,
                width: 1.5,
              ),
            ),
            child: Text(
              '${index + 1}',
              style: AppTypography.label(
                  color: reached ? AppColors.surface : AppColors.primary),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: AppTypography.caption(
              color: current ? AppColors.primary : AppColors.inkMuted,
            ).copyWith(fontWeight: current ? FontWeight.w700 : null),
          ),
        ],
      ),
    );
  }
}
