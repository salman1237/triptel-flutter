import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/push_providers.dart';
import '../data/notifications_api.dart';

/// FR-G18: the in-app inbox -- every push this account was sent (plan
/// expiring, data running low, Triptel announcements), newest first, so a
/// dismissed phone notification isn't lost. Opened from the Home bell and
/// from tapping a push that isn't about one eSIM.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  // A push that arrived while the app was in the background is on the
  // server but not in this list: reload when the app comes back.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(notificationsProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(notificationsProvider);
    // Opened straight from a notification there may be nothing underneath:
    // Back then goes Home instead of closing the app.
    final canPop = context.canPop();
    void goHome() => context.go('/home');
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) goHome();
      },
      child: TriptelScaffold(
        key: const ValueKey('notifications-screen'),
        appBar: AppBar(
          centerTitle: true,
          leading: canPop
              ? null
              : IconButton(
                  key: const ValueKey('notifications-home'),
                  tooltip: 'Back to Home',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: goHome,
                ),
          title: Text('Notifications', style: AppTypography.headline()),
        ),
        scrollable: false,
        body: switch (async) {
          AsyncData(:final value) => value.isEmpty
              ? RefreshIndicator(
                  onRefresh: () => ref.refresh(notificationsProvider.future),
                  child: LayoutBuilder(
                    builder: (context, box) => ListView(
                      key: const ValueKey('notifications-empty'),
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: box.maxHeight,
                          child: const Center(
                            child: EmptyState(
                              icon: Icons.notifications_none_rounded,
                              message: "No notifications yet. We'll tell you "
                                  'here when a plan is about to expire or '
                                  'running low on data.',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => ref.refresh(notificationsProvider.future),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    itemCount: value.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) =>
                        _NotificationRow(notification: value[i]),
                  ),
                ),
          AsyncError() => Center(
              child: ErrorState(
                message: "We couldn't load your notifications.",
                onRetry: () => ref.invalidate(notificationsProvider),
              ),
            ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({required this.notification});

  final AppNotification notification;

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final (icon, accent) = switch (n.kind) {
      'EXPIRY' => (Icons.schedule_rounded, AppColors.warning),
      'LOW_DATA' => (Icons.data_usage_rounded, AppColors.danger),
      'SUPPORT_REPLY' => (Icons.support_agent_rounded, AppColors.sky),
      'ESIM_READY' => (Icons.sim_card_rounded, AppColors.success),
      'ESIM_TOPUP' => (Icons.add_chart_rounded, AppColors.primary),
      'ORDER_REFUNDED' => (Icons.replay_rounded, AppColors.warning),
      'WALLET_CREDIT' => (
          Icons.account_balance_wallet_outlined,
          AppColors.success
        ),
      'WITHDRAWAL' => (Icons.payments_outlined, AppColors.primary),
      _ => (Icons.campaign_outlined, AppColors.primary),
    };
    final route = routeForPushData(n.data);
    final opensEsim = route != '/notifications';
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: InkWell(
        key: ValueKey('notification-row-${n.id}'),
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: opensEsim ? () => context.push(route) : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TintedIcon(icon: icon, accent: accent, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(n.title, style: AppTypography.label()),
                    const SizedBox(height: 4),
                    Text(n.body, style: AppTypography.body()),
                    if (n.createdAt != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        DateFormat.yMMMd().add_jm().format(n.createdAt!),
                        style: AppTypography.caption(color: AppColors.inkMuted),
                      ),
                    ],
                  ],
                ),
              ),
              if (opensEsim) ...[
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: AppColors.inkMuted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
