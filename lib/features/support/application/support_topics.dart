/// FR-R17: the Support tab's topic tiles, as data so the help search can
/// filter them. Each topic's `name` keys its tile and maps to one real destination in the
/// screen (no topic without a working screen behind it). FR-F11: no
/// "Contact us" tile -- it repeated Chat with Support; Contact Support
/// stays reachable from the chat's menu.
enum SupportTopic {
  install('Install eSIM', 'Step-by-step', 'setup activate qr code guide add'),
  troubleshoot('Troubleshoot', 'Quick fixes',
      'problem issue fix not working internet roaming help'),
  faq('FAQs', 'Quick answers', 'questions answers help refund validity'),
  compatibility('Device compatibility', 'Check your phone',
      'phone supported check works'),
  checkData('Check data', 'Usage and validity',
      'usage balance remaining my esims plan'),
  conversations('My conversations', 'Your support chats',
      'tickets messages chats history'),
  track('Track an eSIM', 'With a tracking link', 'order status link delivery');

  const SupportTopic(this.label, this.subtitle, this.keywords);

  final String label;

  /// The tile's second line (screenbook p25's "FAQs / Quick answers").
  final String subtitle;

  /// Extra words a customer might type for this topic.
  final String keywords;
}

/// Topics whose label or keywords contain every word of [query]
/// (case-insensitive). An empty query keeps all of [topics], in order.
List<SupportTopic> filterSupportTopics(
    String query, Iterable<SupportTopic> topics) {
  final words = query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return topics.toList();
  return topics.where((t) {
    final haystack = '${t.label} ${t.keywords}'.toLowerCase();
    return words.every(haystack.contains);
  }).toList();
}
