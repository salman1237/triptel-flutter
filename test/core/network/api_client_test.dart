import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triptel/core/network/api_client.dart';
import 'package:triptel/core/network/api_exception.dart';

/// Fails the way Dio's real adapter does when its connect timeout fires.
class _TimeoutAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<List<int>>? requestStream, Future<void>? cancelFuture) {
    throw DioException.connectionTimeout(
        timeout: options.connectTimeout!, requestOptions: options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('FR-G09: the shared client sets the NFR connect/receive timeouts', () {
    final dio = Dio();
    ApiClient(dio: dio);
    expect(dio.options.connectTimeout, const Duration(seconds: 10));
    expect(dio.options.receiveTimeout, const Duration(seconds: 30));
  });

  test('FR-G09: a timed-out request becomes a readable ApiException', () async {
    final dio = Dio()..httpClientAdapter = _TimeoutAdapter();
    final client = ApiClient(dio: dio);
    await expectLater(
      client.get('/settings/public'),
      throwsA(isA<ApiException>()
          .having((e) => e.message, 'message', contains('taking too long'))
          .having((e) => e.timedOut, 'timedOut', isTrue)),
    );
  });

  test('FR-G09: a per-call receive timeout reaches the request', () async {
    RequestOptions? seen;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        seen = o;
        h.reject(DioException(requestOptions: o, message: 'stop'));
      }));
    final client = ApiClient(dio: dio);
    await expectLater(
        client.post('/orders/checkout', receiveTimeout: apiMoneyReceiveTimeout),
        throwsA(isA<ApiException>()));
    expect(seen!.receiveTimeout, const Duration(seconds: 90));
  });
}
