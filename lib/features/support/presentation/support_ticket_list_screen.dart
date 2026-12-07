import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/support_providers.dart';
import '../application/ticket_status_chip.dart';
import '../data/models/support_ticket.dart';

/// FR-1101 / FR-R22 (screenbook p32): conversation history. `GET
/// /support/tickets`, newest activity first (sorted server-side). Each
/// card: an AI or agent icon and "With Triptel AI" / "With Support" from
/// the ticket's real `ai_enabled` (neither when absent), subject,
/// reference, last activity, status chip. Rows open FR-1103's thread. The
/// "+" action and empty-state CTA open FR-1102's new-ticket form.
class SupportTicketListScreen extends ConsumerWidget {
  const SupportTicketListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ticketsAsync = ref.watch(supportTicketsProvider);

    return TriptelScaffold(
      key: const ValueKey('support-ticket-list-screen'),
      appBar: AppBar(
        centerTitle: true,
        title: Text('Conversation history', style: AppTypography.headline()),
        actions: [
          IconButton(
            key: const ValueKey('support-new-ticket-button'),
            tooltip: 'New ticket',
            icon: const Icon(Icons.add),
            onPressed: () => context.push('/support/new'),
          ),
        ],
      ),
      scrollable: false,
      body: switch (ticketsAsync) {
        AsyncData(:final value) => value.isEmpty
            ? Center(
                child: EmptyState(
                  icon: Icons.support_agent_outlined,
                  message: "You haven't contacted support yet.",
                  ctaLabel: 'New ticket',
                  onCtaPressed: () => context.push('/support/new'),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 12),
                itemCount: value.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, i) => _TicketRow(ticket: value[i]),
              ),
        AsyncError() => Center(
            child: ErrorState(
              message: "We couldn't load your support tickets.",
              onRetry: () => ref.invalidate(supportTicketsProvider),
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _TicketRow extends StatelessWidget {
  const _TicketRow({required this.ticket});

  final SupportTicket ticket;

  @override
  Widget build(BuildContext context) {
    final chip = ticketStatusChip(ticket.status);
    final lastActivity = ticket.lastMessageAt ?? ticket.createdAt;
    final ai = ticket.aiEnabled;
    final (icon, accent) = switch (ai) {
      true => (Icons.smart_toy_outlined, AppColors.primary),
      false => (Icons.support_agent_rounded, AppColors.success),
      null => (Icons.forum_outlined, AppColors.sky),
    };
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: InkWell(
        key: ValueKey('support-ticket-row-${ticket.id}'),
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: () => context.push('/support/${ticket.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              TintedIcon(
                  key: ValueKey('support-ticket-icon-${ticket.id}'),
                  icon: icon,
                  accent: accent,
                  size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ticket.subject, style: AppTypography.label()),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 6,
                      children: [
                        if (ai != null)
                          Text(
                            ai ? 'With Triptel AI' : 'With Support',
                            key: ValueKey('support-ticket-with-${ticket.id}'),
                            style: AppTypography.caption(
                                color: AppColors.inkMuted),
                          ),
                        Text(ticket.reference,
                            style: AppTypography.caption(
                                color: AppColors.inkMuted)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (lastActivity != null)
                          Expanded(
                            child: Text(
                              DateFormat.yMMMd()
                                  .add_jm()
                                  .format(lastActivity.toLocal()),
                              style: AppTypography.caption(
                                  color: AppColors.inkMuted),
                            ),
                          )
                        else
                          const Spacer(),
                        StatusChip(label: chip.label, tone: chip.tone),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, color: AppColors.inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}
