import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('generated API client matches tool/spec/swagger.v1.json', () async {
    final result = await Process.run('dart', [
      'run',
      'tool/generate.dart',
      '--check',
    ]);
    expect(
      result.exitCode,
      0,
      reason:
          'Run `dart run tool/generate.dart` to regenerate.\n'
          '${result.stdout}${result.stderr}',
    );
  });
}
