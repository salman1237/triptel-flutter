import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../bootstrap/application/bootstrap_providers.dart';
import '../data/faq_api.dart';
import '../data/models/faq_article.dart';

final faqApiProvider =
    Provider<FaqApi>((ref) => FaqApiImpl(ref.watch(apiClientProvider)));

/// FR-R23: every active article, fetched each time the screen opens
/// (autoDispose -- newly published FAQs show without an app restart);
/// search and the tag chips filter on the device (the list is small).
final faqProvider = FutureProvider.autoDispose<List<FaqArticle>>(
    (ref) => ref.watch(faqApiProvider).getFaq());

/// FR-R23: the chips -- the API has no categories, so they come from the
/// articles' own tags, most used first (ties alphabetical), capped so the
/// row stays a row.
List<String> faqTagChips(List<FaqArticle> articles, {int max = 8}) {
  final counts = <String, int>{};
  final display = <String, String>{};
  for (final a in articles) {
    for (final t in a.tags.toSet()) {
      final key = t.toLowerCase();
      counts[key] = (counts[key] ?? 0) + 1;
      display.putIfAbsent(key, () => t);
    }
  }
  final keys = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0 ? byCount : a.compareTo(b);
    });
  return [for (final k in keys.take(max)) display[k]!];
}

/// FR-R23: the backend's own matching rules, on the device -- [query] is a
/// case-insensitive substring of title, body or a tag; [tag] matches one
/// whole tag, case-insensitive. Null/empty = no filter.
List<FaqArticle> filterFaq(List<FaqArticle> articles,
    {String query = '', String? tag}) {
  final q = query.trim().toLowerCase();
  final t = tag?.toLowerCase();
  return [
    for (final a in articles)
      if ((t == null || a.tags.any((x) => x.toLowerCase() == t)) &&
          (q.isEmpty ||
              a.title.toLowerCase().contains(q) ||
              a.body.toLowerCase().contains(q) ||
              a.tags.any((x) => x.toLowerCase().contains(q))))
        a,
  ];
}
