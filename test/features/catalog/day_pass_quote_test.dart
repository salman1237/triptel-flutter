import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/network/api_client.dart';
import 'package:triptel/core/network/api_exception.dart';
import 'package:triptel/features/catalog/data/day_pass_api.dart';
import 'package:triptel/features/catalog/data/models/day_pass_quote.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body, {this.status = 200});
  final String body;
  final int status;
  RequestOptions? seen;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    seen = options;
    return ResponseBody.fromBytes(utf8.encode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }
}

/// FR-F06b / API.md section 3: `test/fixtures/day_pass_quote.json` is
/// beta's real answer (Japan 3.42GB 7Days row, days=30).
void main() {
  test('parses the real beta quote: EUR cents and total GB', () {
    final q = DayPassQuote.fromJson(
        jsonDecode(File('test/fixtures/day_pass_quote.json').readAsStringSync())
            as Map<String, dynamic>);
    expect(q.productId, 'df4f5c5b-7152-4252-91b0-f623f44330b5');
    expect(q.days, 30);
    expect(q.totalDataGb, 14.65);
    expect(q.retailPrice.eurCents, 3690);
  });

  test('GET /catalog/products/{id}/day-pass-quote?days=N', () async {
    final adapter =
        _Adapter(File('test/fixtures/day_pass_quote.json').readAsStringSync());
    final dio = Dio()..httpClientAdapter = adapter;
    await DayPassApiImpl(ApiClient(dio: dio))
        .quote('df4f5c5b-7152-4252-91b0-f623f44330b5', 30);
    expect(adapter.seen!.path,
        '/catalog/products/df4f5c5b-7152-4252-91b0-f623f44330b5/day-pass-quote');
    expect(adapter.seen!.queryParameters['days'], 30);
  });

  test("a 400 carries the server's own message", () async {
    final dio = Dio()
      ..httpClientAdapter =
          _Adapter('{"detail":"Choose between 1 and 365 days."}', status: 400);
    expect(
      DayPassApiImpl(ApiClient(dio: dio)).quote('x', 366),
      throwsA(isA<ApiException>().having(
          (e) => e.message, 'message', 'Choose between 1 and 365 days.')),
    );
  });
}
