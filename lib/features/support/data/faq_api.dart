import '../../../core/network/api_client.dart';
import 'models/faq_article.dart';

/// FR-R23: the public FAQ (`GET /support/faq`, no auth). Kept apart from
/// [SupportApi] -- it's a read-only public list, and the ticket API's many
/// test fakes shouldn't all need a FAQ method.
abstract class FaqApi {
  Future<List<FaqArticle>> getFaq();
}

class FaqApiImpl implements FaqApi {
  FaqApiImpl(this._client);

  final ApiClient _client;

  @override
  Future<List<FaqArticle>> getFaq() async {
    final response = await _client.get('/support/faq');
    return [
      for (final item in (response as List))
        FaqArticle.fromJson(item as Map<String, dynamic>),
    ];
  }
}
