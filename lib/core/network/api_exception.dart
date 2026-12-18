/// Uniform error shape for every API call, mapped from dio/HTTP failures.
class ApiException implements Exception {
  const ApiException(
      {this.statusCode, required this.message, this.timedOut = false});

  final int? statusCode;
  final String message;

  /// FR-G09: no answer in time. On a call that moves money (wallet
  /// checkout, wallet top-up) the server may still be finishing it, so
  /// callers must say "still processing", never "failed, try again".
  final bool timedOut;

  bool get isUnauthorized => statusCode == 401;
  bool get isSuspended => statusCode == 403 && message == 'Account suspended';
  bool get mustChangePassword =>
      statusCode == 403 &&
      message == 'Please set your own password before buying or moving money.';
  bool get isRateLimited => statusCode == 429;

  @override
  String toString() => 'ApiException($statusCode, $message)';
}
