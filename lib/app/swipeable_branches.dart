import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// FR-G16 (the user's ask, 2026-12-19): swipe left/right to move between
/// the bottom-navbar tabs.
///
/// Replaces `StatefulShellRoute.indexedStack`'s IndexedStack with a
/// [PageView] of the same branch navigators. What the IndexedStack gave for
/// free is kept on purpose:
/// - each tab keeps its state (go_router keeps branch navigators alive);
/// - an off-screen tab's tickers stop ([TickerMode] off), so e.g. the
///   Account tab's welcome video pauses (LoopingVideo reads TickerMode).
///
/// A navbar tap *jumps* (no slide through the tabs in between). A swipe
/// switches the branch (`goBranch`, navbar follows) as soon as it passes
/// the halfway point -- PageView's onPageChanged -- like most tabbed apps;
/// dragging back past halfway switches back. Branches are preloaded
/// (router.dart), so a never-opened tab isn't blank mid-swipe. Each branch
/// has one root route and every detail screen is a top-level route pushed
/// over the shell, so a swipe can never leave a half-finished sub-page.
/// go_router keeps each branch navigator alive itself.
class SwipeableBranches extends StatefulWidget {
  const SwipeableBranches({
    super.key,
    required this.navigationShell,
    required this.children,
  });

  final StatefulNavigationShell navigationShell;
  final List<Widget> children;

  @override
  State<SwipeableBranches> createState() => _SwipeableBranchesState();
}

class _SwipeableBranchesState extends State<SwipeableBranches> {
  late final PageController _controller =
      PageController(initialPage: widget.navigationShell.currentIndex);

  @override
  void didUpdateWidget(covariant SwipeableBranches oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget.navigationShell.currentIndex;
    if (_controller.hasClients &&
        (_controller.page?.round() ?? target) != target) {
      _controller.jumpToPage(target);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    if (index != widget.navigationShell.currentIndex) {
      widget.navigationShell.goBranch(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.navigationShell.currentIndex;
    return PageView(
      key: const ValueKey('shell-pages'),
      controller: _controller,
      onPageChanged: _onPageChanged,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          TickerMode(
            enabled: i == current,
            child: widget.children[i],
          ),
      ],
    );
  }
}
