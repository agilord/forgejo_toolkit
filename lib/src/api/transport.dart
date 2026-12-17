import 'dart:typed_data';

/// How the body of a response should be returned by [ForgejoTransport.call].
enum ForgejoResponseType {
  /// Decode the body as JSON (`null` for an empty body).
  json,

  /// Return the body as a [String].
  text,

  /// Return the body as [Uint8List].
  bytes,

  /// Ignore the body and return `null`.
  none,
}

/// A file to be sent as part of a `multipart/form-data` request.
class ForgejoUpload {
  final List<int> bytes;

  final String filename;

  /// Creates an upload of [bytes] that the server sees as [filename].
  const ForgejoUpload(this.bytes, {required this.filename});
}

/// The HTTP layer used by the generated API classes.
abstract interface class ForgejoTransport {
  /// Calls the API endpoint at [path] (relative to `/api/v1`).
  ///
  /// [query] values may be `null` (omitted), scalars, [DateTime] or lists
  /// (sent as repeated keys). At most one of [json], [text] and [files] /
  /// [fields] should be used for the request body.
  ///
  /// Throws a `ForgejoException` for network errors and non-2xx responses.
  Future<Object?> call(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? json,
    String? text,
    Map<String, String>? fields,
    Map<String, ForgejoUpload>? files,
    ForgejoResponseType responseType = ForgejoResponseType.json,
  });
}

/// Encodes a path parameter, keeping `/` (for file paths and branch names).
String forgejoPathParam(Object value) =>
    value.toString().split('/').map(Uri.encodeComponent).join('/');
