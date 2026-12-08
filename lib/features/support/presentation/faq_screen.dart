import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/faq_providers.dart';
import '../application/open_support_chat.dart';
import '../data/models/faq_article.dart';

/// FR-R23 (screenbook p21): the staff-written FAQ (`GET /support/faq`) --
/// search, tag chips (the API has no categories), and an accordion. Only
/// real articles: an empty list is an honest empty state with a way to a
/// person, never placeholder questions.
class FaqScreen extends ConsumerStatefulWidget {
  const FaqScreen({super.key});

  @override
  ConsumerState<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends ConsumerState<FaqScreen> {
  final _search = TextEditingController();
  String _query = '';
  String? _tag;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final faqAsync = ref.watch(faqProvider);
    return Scaffold(
      key: const ValueKey('faq-screen'),
      backgroundColor: AppColors.lilac50,
      appBar: AppBar(
        backgroundColor: AppColors.lilac50,
        surfaceTintColor: AppColors.lilac50,
        title: Text('FAQs', style: AppTypography.headline()),
      ),
      body: switch (faqAsync) {
        AsyncData(:final value) => _body(value),
        AsyncError() => Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.gutter),
              child: ErrorState(
                message: "We couldn't load the FAQs.",
                onRetry: () => ref.invalidate(faqProvider),
              ),
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(faqProvider);
    try {
      await ref.read(faqProvider.future);
    } catch (_) {
      // The screen shows the ErrorState.
    }
  }

  Widget _body(List<FaqArticle> all) {
    if (all.isEmpty) {
      // Pull to refresh works here too: articles published while the
      // screen is open show up.
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.gutter),
          children: [
            const SizedBox(height: 80),
            EmptyState(
              key: const ValueKey('faq-empty'),
              icon: Icons.help_outline_rounded,
              message: 'No FAQs yet. Our team is happy to help in the chat.',
              ctaLabel: 'Chat with Support',
              onCtaPressed: () => openSupportChat(context, ref),
            ),
          ],
        ),
      );
    }
    final tags = faqTagChips(all);
    final tag = tags.contains(_tag) ? _tag : null;
    final shown = filterFaq(all, query: _query, tag: tag);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter, 4, AppSpacing.gutter, AppSpacing.gutter),
        children: [
          Semantics(
            label: 'Search FAQs',
            child: SearchPill(
              key: const ValueKey('faq-search'),
              hintText: 'Search FAQs (e.g. refund, data, validity)',
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 12),
            FilterChips(
              key: const ValueKey('faq-tags'),
              options: ['All', ...tags],
              selectedIndex: tag == null ? 0 : tags.indexOf(tag) + 1,
              onChanged: (i) =>
                  setState(() => _tag = i == 0 ? null : tags[i - 1]),
            ),
          ],
          const SizedBox(height: 12),
          if (shown.isEmpty)
            Padding(
              key: const ValueKey('faq-no-match'),
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text('No FAQs match. Try another word.',
                  textAlign: TextAlign.center,
                  style: AppTypography.body(color: AppColors.inkMuted)),
            )
          else
            for (final a in shown) ...[
              _FaqTile(article: a),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.article});

  final FaqArticle article;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.card - 8);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: radius,
        boxShadow: const [appCardShadow],
      ),
      child: Theme(
        // No divider lines when a tile opens (p21's flat cards).
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey('faq-item-${article.id}'),
          shape: RoundedRectangleBorder(borderRadius: radius),
          collapsedShape: RoundedRectangleBorder(borderRadius: radius),
          iconColor: AppColors.primary,
          collapsedIconColor: AppColors.inkMuted,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: Text(article.title, style: AppTypography.label()),
          children: [
            Text(article.body,
                key: ValueKey('faq-body-${article.id}'),
                style: AppTypography.body(color: AppColors.inkMuted)),
          ],
        ),
      ),
    );
  }
}
