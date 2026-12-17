/// The exception of all toolkit failures.
class ForgejoException implements Exception {
  final String message;

  /// The underlying cause, if any.
  final Object? cause;

  final StackTrace? stackTrace;

  /// The HTTP status of an API error.
  final int? statusCode;

  ForgejoException(
    this.message, {
    this.cause,
    this.stackTrace,
    this.statusCode,
  });

  @override
  String toString() {
    final buffer = StringBuffer('$runtimeType: $message');
    if (statusCode != null) {
      buffer.write(' (HTTP $statusCode)');
    }
    if (cause != null) {
      buffer.write('\nCaused by: $cause');
    }
    return buffer.toString();
  }
}

/// The server answered an API request with a non-2xx [statusCode].
class ForgejoApiException extends ForgejoException {
  @override
  int get statusCode => super.statusCode!;

  ForgejoApiException(super.message, {required int super.statusCode});
}

/// A request did not complete within the client's timeout.
class ForgejoTimeoutException extends ForgejoException {
  ForgejoTimeoutException(super.message, {super.cause, super.stackTrace});
}
