class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException({required this.message, this.statusCode});

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class NetworkException extends ApiException {
  NetworkException({super.message = 'No internet connection'});
}

class UnauthorizedException extends ApiException {
  UnauthorizedException({
    super.message = 'Unauthorized',
    super.statusCode = 401,
  });
}

/// Returns a clean, user-facing error message from any caught exception.
/// Avoids exposing raw Dart stack traces or internal API messages.
String userMessage(
  Object e, {
  String fallback = 'Something went wrong. Please try again.',
}) {
  if (e is NetworkException)
    return 'No internet connection. Please check your network.';
  if (e is UnauthorizedException)
    return 'Session expired. Please log in again.';
  if (e is ApiException) {
    final msg = e.message.trim();
    if (msg.isNotEmpty) return msg;
    return fallback;
  }
  final raw = e.toString();
  if (raw.startsWith('Exception: ')) return raw.replaceFirst('Exception: ', '');
  if (raw.startsWith('ApiException')) return fallback;
  return fallback;
}
