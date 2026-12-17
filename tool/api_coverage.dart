// Reports which operations of the generated API were exercised by the tests.
//
//   rm -rf .dart_tool/api_coverage && dart test && dart run tool/api_coverage.dart
//
// Options:
//   --min <percent>   exit with an error if fewer operations than this succeed
//                     or are documented in tool/spec/coverage_exclusions.txt
//   --list            list every uncovered operation
//   (documented exceptions: tool/spec/coverage_exclusions.txt)
import 'dart:io';

import 'package:forgejo_toolkit/src/api/generated/operations.dart';

const hitsDir = '.dart_tool/api_coverage';
const exclusionsPath = 'tool/spec/coverage_exclusions.txt';

void main(List<String> args) {
  final min = args.contains('--min')
      ? double.parse(args[args.indexOf('--min') + 1])
      : null;

  final templates = [
    for (final (method, path, group, name) in forgejoOperations)
      _Op(method, path, group, name),
  ];

  final hitFiles = Directory(hitsDir).existsSync()
      ? Directory(hitsDir).listSync().whereType<File>().toList()
      : <File>[];
  if (hitFiles.isEmpty) {
    stderr.writeln('No coverage data in $hitsDir; run `dart test` first.');
    exit(2);
  }
  var unmatched = 0;
  for (final line in [for (final f in hitFiles) ...f.readAsLinesSync()]) {
    final parts = line.split(' ');
    if (parts.length != 3) continue;
    final op = _match(templates, parts[0], parts[1]);
    if (op == null) {
      unmatched++;
      continue;
    }
    final status = int.tryParse(parts[2]) ?? 0;
    op.calls++;
    if (status >= 200 && status < 300) op.ok++;
  }

  final exclusions = <String, String>{};
  if (File(exclusionsPath).existsSync()) {
    for (final line in File(exclusionsPath).readAsLinesSync()) {
      final t = line.trim();
      if (t.isEmpty || t.startsWith('#')) continue;
      final i = t.indexOf('#');
      final key = (i < 0 ? t : t.substring(0, i)).trim();
      exclusions[key] = i < 0 ? '' : t.substring(i + 1).trim();
    }
  }

  final ok = templates.where((o) => o.ok > 0).toList();
  final documented = templates
      .where((o) => o.ok == 0 && o.calls > 0 && exclusions.containsKey(o.key))
      .toList();
  final undocumented = templates
      .where((o) => o.ok == 0 && o.calls > 0 && !exclusions.containsKey(o.key))
      .toList();
  final missing = templates.where((o) => o.calls == 0).toList();
  final stale = templates
      .where((o) => o.ok > 0 && exclusions.containsKey(o.key))
      .toList();
  final percent = 100 * (ok.length + documented.length) / templates.length;

  stdout.writeln(
    'Succeeded ${ok.length}/${templates.length}; ${documented.length} '
    'documented as unable to succeed; ${undocumented.length} unexplained '
    'errors; ${missing.length} not called '
    '(${percent.toStringAsFixed(1)}% succeeded or documented).',
  );
  if (stale.isNotEmpty) {
    stdout.writeln(
      'These operations now succeed; remove them from $exclusionsPath:',
    );
    for (final o in stale) {
      stdout.writeln('  ${o.key}');
    }
  }
  if (unmatched > 0) {
    stdout.writeln('$unmatched recorded calls matched no operation.');
  }
  if (args.contains('--list')) {
    for (final o in [...undocumented, ...missing]) {
      stdout.writeln('${o.calls == 0 ? 'missing  ' : 'errors   '}${o.key}');
    }
  }
  if (min != null && percent < min) {
    stderr.writeln('Coverage ${percent.toStringAsFixed(1)}% is below $min%.');
    exit(1);
  }
}

class _Op {
  _Op(this.method, this.path, this.group, this.name)
    : regex = RegExp(
        '^${path.splitMapJoin(RegExp(r'\{[^}]+\}'), onMatch: (_) => r'[^/]+', onNonMatch: RegExp.escape)}\$',
      ),
      loose = RegExp(
        '^${path.splitMapJoin(RegExp(r'\{[^}]+\}'), onMatch: (_) => '.+', onNonMatch: RegExp.escape)}\$',
      ),
      literals = path.replaceAll(RegExp(r'\{[^}]+\}'), '').length;
  final String method, path, group, name;
  final RegExp regex, loose;
  final int literals;
  int calls = 0, ok = 0;
  String get key => '$method $path';
}

_Op? _match(List<_Op> ops, String method, String path) {
  for (final pattern in [(_Op o) => o.regex, (_Op o) => o.loose]) {
    final candidates =
        ops
            .where((o) => o.method == method && pattern(o).hasMatch(path))
            .toList()
          ..sort((a, b) => b.literals.compareTo(a.literals));
    if (candidates.isNotEmpty) return candidates.first;
  }
  return null;
}
