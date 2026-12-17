/// HTTP client that records every API call, for `tool/api_coverage.dart`.
library;

import 'dart:io';

import 'package:http/http.dart' as http;

/// Appends `METHOD /path STATUS` lines to a coverage log.
///
/// Every client writes to its own `hits-*.log` file in the directory given by
/// `FORGEJO_API_COVERAGE` (default `.dart_tool/api_coverage`), because test
/// files run in parallel isolates and appends from several writers can be
/// lost. `tool/api_coverage.dart` reads all of them.
class RecordingHttpClient extends http.BaseClient {
  final http.Client _inner;
  late final RandomAccessFile? _log = _openLog();

  RecordingHttpClient([http.Client? inner]) : _inner = inner ?? http.Client();

  RandomAccessFile? _openLog() {
    try {
      final dir =
          Platform.environment['FORGEJO_API_COVERAGE'] ??
          '.dart_tool/api_coverage';
      Directory(dir).createSync(recursive: true);
      final name =
          'hits-$pid-${DateTime.now().microsecondsSinceEpoch}-$hashCode.log';
      return File('$dir/$name').openSync(mode: FileMode.write);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request);
    final path = request.url.path;
    final api = path.indexOf('/api/v1');
    if (api >= 0) {
      final line =
          '${request.method} ${path.substring(api + 7)} ${response.statusCode}\n';
      _log?.writeStringSync(line);
      _log?.flushSync();
    }
    return response;
  }

  @override
  void close() {
    _log?.closeSync();
    _inner.close();
  }
}
