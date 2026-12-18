import 'dart:typed_data';

import 'package:dio/dio.dart';
import '../config/env.dart';
import 'api_exception.dart';

/// FR-G09 / Non_Functional_Requirements.md "Reliability": without these a
/// stalled connection waits forever -- the release APK sat on the splash
/// (bootstrap never resolved) instead of reaching the retry screen.
const apiConnectTimeout = Duration(seconds: 10);
const apiReceiveTimeout = Duration(seconds: 30);

/// A wallet checkout moves money before it answers (the backend debits the
/// wallet, then orders from the supplier): a client-side timeout there
/// would show an error for an order that is really going through (Rules:
/// a timeout is never a failure). It gets a much longer wait.
const apiMoneyReceiveTimeout = Duration(seconds: 90);

/// The single `dio` client in the app (Architecture.md). Only this class adds
/// `Authorization` — via [tokenProvider], set once auth (FR-107) exists.
class ApiClient {
  ApiClient({Dio? dio, this.tokenProvider}) : _dio = dio ?? Dio() {
    _dio.options.baseUrl = Env.apiBaseUrl;
    _dio.options.connectTimeout = apiConnectTimeout;
    _dio.options.receiveTimeout = apiReceiveTimeout;
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await tokenProvider?.call();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;

  /// Returns the current JWT, or null when signed out. Wired by auth (FR-107).
  final Future<String?> Function()? tokenProvider;

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _unwrap(() => _dio.get(path, queryParameters: query));

  Future<dynamic> post(String path,
          {Object? data,
          Map<String, dynamic>? query,
          Duration? receiveTimeout}) =>
      _unwrap(() => _dio.post(path,
          data: data,
          queryParameters: query,
          options: receiveTimeout == null
              ? null
              : Options(receiveTimeout: receiveTimeout)));

  Future<dynamic> put(String path, {Object? data}) =>
      _unwrap(() => _dio.put(path, data: data));

  Future<dynamic> delete(String path) => _unwrap(() => _dio.delete(path));

  /// Downloads raw bytes with the auth header attached (FR-1103: support
  /// attachments need `Authorization`, which an `Image.network`/`WebView`
  /// can't add on its own -- API.md section 12).
  Future<Uint8List> getBytes(String path) async {
    try {
      final response = await _dio.get<List<int>>(
        path,
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(response.data ?? const []);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<dynamic> _unwrap(Future<Response<dynamic>> Function() call) async {
    try {
      final response = await call();
      return response.data;
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  ApiException _toApiException(DioException e) {
    final status = e.response?.statusCode;
    final detail = e.response?.data is Map ? e.response?.data['detail'] : null;
    final timedOut = e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout;
    final message = detail is String
        ? detail
        : (detail != null
            ? detail.toString()
            : timedOut
                ? 'Triptel is taking too long to respond. Check your '
                    'connection and try again.'
                : e.message ?? 'Network error');
    return ApiException(
        statusCode: status, message: message, timedOut: timedOut);
  }
}
