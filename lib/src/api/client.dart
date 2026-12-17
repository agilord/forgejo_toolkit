import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../exceptions.dart';
import 'auth.dart';
import 'generated/apis.dart';
import 'transport.dart';

/// HTTP client for the Forgejo API; the API groups (`issues`, `repos`, ...)
/// are generated (see `tool/generate.dart`) and come in through [ForgejoApis].
class ForgejoClient with ForgejoApis implements ForgejoTransport {
  /// Base URL of the instance, without `/api/v1` and a trailing `/`.
  final String baseUrl;

  /// The credentials sent with every request.
  final ForgejoAuth auth;
  final http.Client _httpClient;
  final bool _ownsHttpClient;

  /// How long a request may take (sending it and receiving the whole
  /// response) before it fails; `null` waits indefinitely.
  final Duration? timeout;

  /// Creates a client for the instance at [baseUrl].
  ///
  /// A given [httpClient] stays owned by the caller: [dispose] does not
  /// close it.
  ForgejoClient({
    required String baseUrl,
    required this.auth,
    http.Client? httpClient,
    this.timeout = const Duration(minutes: 2),
  }) : baseUrl = baseUrl.endsWith('/')
           ? baseUrl.substring(0, baseUrl.length - 1)
           : baseUrl,
       _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  @override
  Future<Object?> call(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? json,
    String? text,
    Map<String, String>? fields,
    Map<String, ForgejoUpload>? files,
    ForgejoResponseType responseType = ForgejoResponseType.json,
  }) async {
    try {
      final uri = _uri(path, query);
      final request = (files != null || fields != null)
          ? _multipart(method, uri, fields, files)
          : http.Request(method, uri);

      request.headers['Accept'] = 'application/json';
      request.headers['Authorization'] = auth.authorizationHeader;
      if (request is http.Request) {
        if (json != null) {
          request.headers['Content-Type'] = 'application/json';
          request.body = jsonEncode(json);
        } else if (text != null) {
          request.headers['Content-Type'] = 'text/plain';
          request.body = text;
        }
      }

      Future<http.Response> send() async =>
          http.Response.fromStream(await _httpClient.send(request));
      final response = await (timeout == null
          ? send()
          : send().timeout(timeout!));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ForgejoApiException(
          '$method $path failed: ${_errorMessage(response)}',
          statusCode: response.statusCode,
        );
      }
      switch (responseType) {
        case ForgejoResponseType.none:
          return null;
        case ForgejoResponseType.text:
          return response.body;
        case ForgejoResponseType.bytes:
          return Uint8List.fromList(response.bodyBytes);
        case ForgejoResponseType.json:
          if (response.bodyBytes.isEmpty) return null;
          return jsonDecode(utf8.decode(response.bodyBytes));
      }
    } catch (e, st) {
      if (e is ForgejoException) rethrow;
      if (e is TimeoutException) {
        throw ForgejoTimeoutException(
          '$method $path timed out',
          cause: e,
          stackTrace: st,
        );
      }
      throw ForgejoException('$method $path failed', cause: e, stackTrace: st);
    }
  }

  Uri _uri(String path, Map<String, Object?>? query) {
    final params = <String, Object>{};
    query?.forEach((key, value) {
      if (value == null) return;
      if (value is Iterable) {
        params[key] = [for (final v in value) _queryValue(v)];
      } else {
        params[key] = _queryValue(value);
      }
    });
    final uri = Uri.parse('$baseUrl/api/v1$path');
    return params.isEmpty ? uri : uri.replace(queryParameters: params);
  }

  static String _queryValue(Object? v) =>
      v is DateTime ? v.toUtc().toIso8601String() : '$v';

  static http.BaseRequest _multipart(
    String method,
    Uri uri,
    Map<String, String>? fields,
    Map<String, ForgejoUpload>? files,
  ) {
    final request = http.MultipartRequest(method, uri);
    if (fields != null) request.fields.addAll(fields);
    files?.forEach((name, upload) {
      request.files.add(
        http.MultipartFile.fromBytes(
          name,
          upload.bytes,
          filename: upload.filename,
        ),
      );
    });
    return request;
  }

  static String _errorMessage(http.Response response) {
    try {
      final data = jsonDecode(response.body);
      if (data is Map && data['message'] is String) {
        return data['message'] as String;
      }
    } catch (_) {
      // Not JSON.
    }
    final body = response.body.trim();
    return body.isEmpty ? 'HTTP ${response.statusCode}' : body;
  }

  /// Closes the HTTP client, unless it was passed in.
  void dispose() {
    if (_ownsHttpClient) _httpClient.close();
  }
}
