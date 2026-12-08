/// `GET /support/faq` item (API.md section 12, backend FR-M04): a
/// staff-written help article. `body` is plain text; `tags` arrive already
/// split and trimmed.
class FaqArticle {
  const FaqArticle({
    required this.id,
    required this.title,
    required this.body,
    required this.tags,
  });

  final String id;
  final String title;
  final String body;
  final List<String> tags;

  factory FaqArticle.fromJson(Map<String, dynamic> json) => FaqArticle(
        id: json['id'] as String,
        title: (json['title'] as String?) ?? '',
        body: (json['body'] as String?) ?? '',
        tags: [
          for (final t in (json['tags'] as List?) ?? const [])
            if (t is String && t.trim().isNotEmpty) t.trim(),
        ],
      );
}
