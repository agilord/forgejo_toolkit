// Updates the generated API client to a Forgejo release, in one command.
//
//   dart run tool/update_api.dart                  # latest release
//   dart run tool/update_api.dart --version 17.1.0 # a specific release
//   dart run tool/update_api.dart --test           # also run the test suite
//                                                  # and require 100% coverage
//
// Steps: fetch the spec (tool/fetch_swagger.dart), regenerate the client
// (tool/generate.dart), then summarise what changed in the API. Exits with 0
// whether or not the spec changed; CI detects drift with `git diff`.
import 'dart:convert';
import 'dart:io';

const specFile = 'tool/spec/swagger.v1.json';
const _methods = {'get', 'put', 'post', 'delete', 'patch', 'head', 'options'};

/// `METHOD /path -> operationId` for every operation of a spec.
Map<String, String> operations(Map<String, dynamic> spec) => {
  for (final MapEntry(key: path, value: item)
      in (spec['paths'] as Map<String, dynamic>).entries)
    for (final MapEntry(key: method, value: op)
        in (item as Map<String, dynamic>).entries)
      if (_methods.contains(method))
        '${method.toUpperCase()} $path':
            (op as Map<String, dynamic>)['operationId'] as String? ?? '',
};

Map<String, dynamic> readSpec() =>
    jsonDecode(File(specFile).readAsStringSync()) as Map<String, dynamic>;

Future<void> run(List<String> args) async {
  final p = await Process.start(
    Platform.resolvedExecutable,
    args,
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await p.exitCode;
  if (code != 0) {
    stderr.writeln('`dart ${args.join(' ')}` failed with exit code $code');
    exit(code);
  }
}

Future<void> main(List<String> args) async {
  final versionIndex = args.indexOf('--version');
  final fetchArgs = [
    'run',
    'tool/fetch_swagger.dart',
    if (versionIndex >= 0) ...['--version', args[versionIndex + 1]],
  ];

  final oldVersion = File('tool/spec/VERSION').readAsStringSync().trim();
  final Map<String, String> old = File(specFile).existsSync()
      ? operations(readSpec())
      : {};

  await run(fetchArgs);
  await run(['run', 'tool/generate.dart']);

  final newVersion = File('tool/spec/VERSION').readAsStringSync().trim();
  final current = operations(readSpec());
  final added = current.keys.where((k) => !old.containsKey(k)).toList()..sort();
  final removed = old.keys.where((k) => !current.containsKey(k)).toList()
    ..sort();
  final renamed =
      current.keys
          .where((k) => old.containsKey(k) && old[k] != current[k])
          .toList()
        ..sort();

  stdout.writeln(
    '\nForgejo $oldVersion -> $newVersion: '
    '${current.length} operations '
    '(+${added.length} -${removed.length} ~${renamed.length})',
  );
  for (final k in added) {
    stdout.writeln('  + $k');
  }
  for (final k in removed) {
    stdout.writeln('  - $k  (callers of the generated method will break)');
  }
  for (final k in renamed) {
    stdout.writeln('  ~ $k  (${old[k]} -> ${current[k]}: method renamed)');
  }
  if (added.isEmpty && removed.isEmpty && renamed.isEmpty) {
    stdout.writeln('  No operation changes.');
  }

  if (args.contains('--test')) {
    final coverage = Directory('.dart_tool/api_coverage');
    if (coverage.existsSync()) coverage.deleteSync(recursive: true);
    await run(['test']);
    await run(['run', 'tool/api_coverage.dart', '--min', '100']);
  } else {
    stdout.writeln(
      '\nNext: run `dart run tool/update_api.dart --test` (or `dart test` '
      'and `dart run tool/api_coverage.dart --min 100`) to cover new '
      'operations, and review `git diff tool/spec lib/src/api/generated`.',
    );
  }
}
