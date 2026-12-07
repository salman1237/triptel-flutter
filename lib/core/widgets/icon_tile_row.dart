import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'tinted_icon.dart';

/// FR-R02: the screenbook's list row (p10/p13/p16/p22) — tinted icon
/// square, title, optional subtitle, optional trailing widget (a chip or a
/// value like "English"), chevron. Stack them in an [IconTileGroup] for the
/// white-card-with-dividers look.
class IconTileRow extends StatelessWidget {
  const IconTileRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.trailing,
    this.accent = AppColors.primary,
    this.onTap,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? trailing;
  final Color accent;
  final VoidCallback? onTap;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxTrailing = constraints.maxWidth * 0.4;
              return Row(
                children: [
                  TintedIcon(icon: icon, accent: accent),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: AppTypography.label()),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(subtitle!,
                              style: AppTypography.caption(
                                  color: subtitleColor ?? AppColors.inkMuted)),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    // Natural width, capped at 40 % of the row: a wide chip/pill
                    // on a narrow phone scales down instead of overflowing, and
                    // the title keeps the rest (a flex split broke words).
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxTrailing),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: trailing!,
                      ),
                    ),
                  ],
                  if (showChevron && onTap != null) ...[
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right, color: AppColors.inkMuted),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A white card holding [IconTileRow]s separated by `line` dividers.
class IconTileGroup extends StatelessWidget {
  const IconTileGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: const [appCardShadow],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                const Divider(
                    height: 1,
                    indent: 74,
                    endIndent: 16,
                    color: AppColors.line),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}
