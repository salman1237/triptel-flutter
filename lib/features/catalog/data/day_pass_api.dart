import '../../../core/network/api_client.dart';
import 'models/day_pass_quote.dart';

/// FR-F06b: the public Day Pass quote. Its own small API (not on
/// [CatalogApi]) so the catalog's many test fakes don't all need it.
abstract class DayPassApi {
  /// 400 with the server's own message for out-of-range days, a non-Day
  /// Pass row, or a supplier that can't take other durations.
  Future<DayPassQuote> quote(String productId, int days);
}

class DayPassApiImpl implements DayPassApi {
  DayPassApiImpl(this._client);

  final ApiClient _client;

  @override
  Future<DayPassQuote> quote(String productId, int days) async {
    final response = await _client.get(
      '/catalog/products/$productId/day-pass-quote',
      query: {'days': days},
    );
    return DayPassQuote.fromJson(response as Map<String, dynamic>);
  }
}
