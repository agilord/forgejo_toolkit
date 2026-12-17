// Generates the Forgejo API client from tool/spec/swagger.v1.json.
//
// Usage:
//   dart run tool/generate.dart            # (re)generate lib/src/api/generated
//   dart run tool/generate.dart --check    # fail if the committed output is stale
//   dart run tool/generate.dart --report   # also print grouping and warnings
//
// The generator only depends on dart:io and dart:convert, so it keeps working
// when the generated code is broken or missing.
import 'dart:convert';
import 'dart:io';

const specPath = 'tool/spec/swagger.v1.json';
const outputDir = 'lib/src/api/generated';

/// Groups with more operations than this are split by sub-resource.
const splitThreshold = 30;

/// Groups with fewer operations than this are folded into a parent group.
const minGroupSize = 3;

/// Leading operationId words that name the scope, not the operation.
const scopeWords = {
  'repo',
  'issue',
  'org',
  'user',
  'admin',
  'notify',
  'misc',
  'package',
  'settings',
  'activitypub',
};

const reservedWords = {
  'assert', 'break', 'case', 'catch', 'class', 'const', 'continue', 'default',
  'do', 'else', 'enum', 'extends', 'false', 'final', 'finally', 'for', 'if',
  'in', 'is', 'new', 'null', 'rethrow', 'return', 'super', 'switch', 'this',
  'throw', 'true', 'try', 'var', 'void', 'while', 'with',
  // Members of Object
  'hashCode', 'runtimeType', 'toString', 'noSuchMethod',
};

/// Definitions whose spec does not match what the server sends (JSON-LD
/// documents); they are exposed as plain `Map<String, dynamic>`.
const untypedModels = {'ActivityPub', 'ForgeLike', 'ForgeOutbox'};

/// Spec definitions whose names clash with dart:core types.
const coreNames = {
  'Error',
  'Exception',
  'Object',
  'Record',
  'Type',
  'Function',
  'List',
  'Map',
  'Set',
  'String',
  'Symbol',
  'Iterable',
  'Future',
  'Stream',
  'Match',
  'Pattern',
  'Uri',
  'Duration',
  'DateTime',
  'Null',
  'Never',
  'Enum',
  'Comparable',
  'Sink',
  'Invocation',
  'Stopwatch',
  'Expando',
};

late final Map<String, dynamic> spec;
late final Map<String, dynamic> definitions;
late final Map<String, dynamic> responses;
final warnings = <String>[];

Future<void> main(List<String> args) async {
  final check = args.contains('--check');
  final report = args.contains('--report');
  spec = jsonDecode(File(specPath).readAsStringSync()) as Map<String, dynamic>;
  definitions = {
    ...(spec['definitions'] as Map<String, dynamic>),
    for (final name in untypedModels) name: {'type': 'object'},
  };
  responses = (spec['responses'] as Map<String, dynamic>?) ?? {};

  final version = File('tool/spec/VERSION').readAsStringSync().trim();
  final files = <String, String>{};
  files['models.dart'] = generateModels();

  final ops = collectOperations();
  final groups = assignGroups(ops);
  final apiFiles = <String>[];
  for (final entry in groups.entries) {
    final fileName = '${entry.key}_api.dart';
    files[fileName] = generateApi(entry.key, entry.value);
    apiFiles.add(fileName);
  }
  files['apis.dart'] = generateBarrel(version, groups, apiFiles);
  files['operations.dart'] = generateOperations(groups);

  if (report) {
    for (final e in groups.entries) {
      stdout.writeln('${e.value.length.toString().padLeft(4)} ${e.key}');
    }
    stdout.writeln('${ops.length} operations in ${groups.length} groups');
  }
  for (final w in warnings) {
    stderr.writeln('warning: $w');
  }

  final target = check
      ? Directory.systemTemp.createTempSync('forgejo_generate_')
      : Directory(outputDir);
  if (!check) {
    if (target.existsSync()) target.deleteSync(recursive: true);
    target.createSync(recursive: true);
  }
  for (final e in files.entries) {
    File('${target.path}/${e.key}').writeAsStringSync(e.value);
  }
  final format = Process.runSync('dart', [
    'format',
    '-o',
    'write',
    target.path,
  ]);
  if (format.exitCode != 0) {
    stderr.write(format.stderr);
    exit(1);
  }

  if (check) {
    final stale = <String>[];
    final existing = Directory(outputDir).existsSync()
        ? Directory(outputDir)
              .listSync()
              .whereType<File>()
              .map((f) => f.uri.pathSegments.last)
              .toSet()
        : <String>{};
    for (final name in files.keys) {
      final committed = File('$outputDir/$name');
      final fresh = File('${target.path}/$name').readAsStringSync();
      if (!committed.existsSync() || committed.readAsStringSync() != fresh) {
        stale.add(name);
      }
    }
    stale.addAll(existing.difference(files.keys.toSet()));
    target.deleteSync(recursive: true);
    if (stale.isNotEmpty) {
      stderr.writeln('Generated code is stale: ${stale.join(', ')}');
      stderr.writeln('Run: dart run tool/generate.dart');
      exit(1);
    }
    stdout.writeln('Generated code is up to date.');
  } else {
    stdout.writeln('Generated ${files.length} files in $outputDir');
  }
}

// ---------------------------------------------------------------------------
// Names

String camel(String s) {
  final parts = s
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((e) => e.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'value';
  final b = StringBuffer(lowerFirst(parts.first));
  for (final p in parts.skip(1)) {
    b.write(p[0].toUpperCase() + p.substring(1));
  }
  var r = b.toString();
  if (RegExp(r'^[0-9]').hasMatch(r)) r = 'n$r';
  return r;
}

String pascal(String s) {
  final c = camel(s);
  return c[0].toUpperCase() + c.substring(1);
}

String lowerFirst(String s) =>
    s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

String ident(String name) {
  final c = camel(name);
  return reservedWords.contains(c) ? '${c}_' : c;
}

String className(String definition) =>
    coreNames.contains(definition) ? 'Forgejo$definition' : definition;

String doc(String? text, {String indent = ''}) {
  if (text == null || text.trim().isEmpty) return '';
  final lines = text.trim().split('\n');
  final b = StringBuffer();
  for (final l in lines) {
    b.writeln('$indent/// ${l.trimRight()}'.trimRight());
  }
  return b.toString();
}

// ---------------------------------------------------------------------------
// Types

Map<String, dynamic> resolveRef(String ref) {
  final name = ref.split('/').last;
  return definitions[name] as Map<String, dynamic>;
}

bool isModel(Map<String, dynamic> def) =>
    def['type'] == 'object' &&
    def['properties'] is Map &&
    (def['properties'] as Map).isNotEmpty;

String refName(Map<String, dynamic> s) =>
    (s[r'$ref'] as String).split('/').last;

bool isNullTyped(Map<String, dynamic>? s) => s == null;

/// Dart type (non-nullable form) of a schema.
String dartType(Map<String, dynamic>? s) {
  if (s == null || s.isEmpty) return 'dynamic';
  if (s.containsKey(r'$ref')) {
    final name = refName(s);
    final def = definitions[name] as Map<String, dynamic>;
    return isModel(def) ? className(name) : dartType(def);
  }
  switch (s['type']) {
    case 'string':
      return s['format'] == 'date-time' ? 'DateTime' : 'String';
    case 'integer':
      return 'int';
    case 'number':
      return 'double';
    case 'boolean':
      return 'bool';
    case 'file':
      return 'Uint8List';
    case 'array':
      return 'List<${dartType(s['items'] as Map<String, dynamic>?)}>';
    case 'object':
      final ap = s['additionalProperties'];
      return 'Map<String, ${ap is Map<String, dynamic> ? dartType(ap) : 'dynamic'}>';
    default:
      return 'dynamic';
  }
}

String nullable(String type) => type == 'dynamic' ? type : '$type?';

/// Expression decoding the non-null JSON value [e] into [s]'s Dart type.
String decode(Map<String, dynamic>? s, String e, [int depth = 0]) {
  if (s == null || s.isEmpty) return e;
  if (s.containsKey(r'$ref')) {
    final name = refName(s);
    final def = definitions[name] as Map<String, dynamic>;
    return isModel(def)
        ? '${className(name)}.fromJson($e as Map<String, dynamic>)'
        : decode(def, e, depth);
  }
  switch (s['type']) {
    case 'string':
      return s['format'] == 'date-time' ? '_parseDate($e)!' : '$e as String';
    case 'integer':
      return '($e as num).toInt()';
    case 'number':
      return '($e as num).toDouble()';
    case 'boolean':
      return '$e as bool';
    case 'array':
      final items = s['items'] as Map<String, dynamic>?;
      final v = 'e$depth';
      if (items == null || items.isEmpty) return '($e as List).toList()';
      return '($e as List).map(($v) => ${decode(items, v, depth + 1)}).toList()';
    case 'object':
      final ap = s['additionalProperties'];
      if (ap is Map<String, dynamic> && ap.isNotEmpty) {
        final v = 'v$depth';
        return '($e as Map).map((k$depth, $v) => '
            'MapEntry(k$depth as String, ${decode(ap, v, depth + 1)}))';
      }
      return '($e as Map).cast<String, dynamic>()';
    default:
      return e;
  }
}

/// Expression decoding the possibly-null JSON value [e].
String decodeNullable(Map<String, dynamic>? s, String e) {
  final type = dartType(s);
  if (type == 'dynamic') return e;
  if (type == 'String') return '$e as String?';
  if (type == 'bool') return '$e as bool?';
  if (type == 'int') return '($e as num?)?.toInt()';
  if (type == 'double') return '($e as num?)?.toDouble()';
  if (type == 'DateTime') return '_parseDate($e)';
  return '$e == null ? null : ${decode(s, e)}';
}

bool isIdentity(Map<String, dynamic>? s) {
  final t = dartType(s);
  if (t == 'DateTime') return false;
  if (s == null || s.isEmpty) return true;
  if (s.containsKey(r'$ref')) {
    final def = definitions[refName(s)] as Map<String, dynamic>;
    return isModel(def) ? false : isIdentity(def);
  }
  switch (s['type']) {
    case 'array':
      return isIdentity(s['items'] as Map<String, dynamic>?);
    case 'object':
      final ap = s['additionalProperties'];
      return ap is Map<String, dynamic> ? isIdentity(ap) : true;
    default:
      return true;
  }
}

/// Expression encoding the non-null Dart value [e] of [s]'s type to JSON.
String encode(Map<String, dynamic>? s, String e, [int depth = 0]) {
  if (s == null || s.isEmpty || isIdentity(s)) return e;
  if (s.containsKey(r'$ref')) {
    final name = refName(s);
    final def = definitions[name] as Map<String, dynamic>;
    return isModel(def) ? '$e.toJson()' : encode(def, e, depth);
  }
  switch (s['type']) {
    case 'string':
      return '$e.toUtc().toIso8601String()';
    case 'array':
      final v = 'e$depth';
      return '$e.map(($v) => ${encode(s['items'] as Map<String, dynamic>?, v, depth + 1)}).toList()';
    case 'object':
      final ap = s['additionalProperties'] as Map<String, dynamic>;
      final v = 'v$depth';
      return '$e.map((k$depth, $v) => MapEntry(k$depth, ${encode(ap, v, depth + 1)}))';
    default:
      return e;
  }
}

// ---------------------------------------------------------------------------
// Models

String generateModels() {
  final b = StringBuffer(header);
  b.writeln("import 'dart:convert';");
  b.writeln();
  b.writeln('''
DateTime? _parseDate(Object? value) =>
    value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;
''');
  final names = definitions.keys.toList()..sort();
  for (final name in names) {
    final def = definitions[name] as Map<String, dynamic>;
    if (!isModel(def)) continue;
    b.writeln(generateModel(name, def));
  }
  return b.toString();
}

String generateModel(String name, Map<String, dynamic> def) {
  final cls = className(name);
  final props = def['properties'] as Map<String, dynamic>;
  final required = ((def['required'] as List?) ?? const [])
      .cast<String>()
      .toSet();
  final keys = props.keys.toList()..sort();

  final b = StringBuffer();
  b.write(doc(def['description'] as String? ?? def['title'] as String?));
  b.writeln('class $cls {');
  final fieldNames = <String, String>{};
  for (final key in keys) {
    fieldNames[key] = ident(key);
  }
  for (final key in keys) {
    final p = props[key] as Map<String, dynamic>;
    final isReq = required.contains(key);
    final t = dartType(p);
    b.write(doc(p['description'] as String?, indent: '  '));
    b.writeln('  final ${isReq ? t : nullable(t)} ${fieldNames[key]};');
  }
  b.writeln();
  if (keys.isEmpty) {
    b.writeln('  const $cls();');
  } else {
    b.writeln('  const $cls({');
    for (final key in keys) {
      final isReq = required.contains(key);
      b.writeln('    ${isReq ? 'required ' : ''}this.${fieldNames[key]},');
    }
    b.writeln('  });');
  }
  b.writeln();
  b.writeln('  factory $cls.fromJson(Map<String, dynamic> json) => $cls(');
  for (final key in keys) {
    final p = props[key] as Map<String, dynamic>;
    final isReq = required.contains(key);
    final access = "json['$key']";
    final expr = isReq ? decode(p, access) : decodeNullable(p, access);
    b.writeln('    ${fieldNames[key]}: $expr,');
  }
  b.writeln('  );');
  b.writeln();
  b.writeln('  Map<String, dynamic> toJson() => {');
  for (final key in keys) {
    final p = props[key] as Map<String, dynamic>;
    final isReq = required.contains(key);
    final f = fieldNames[key]!;
    if (isReq || dartType(p) == 'dynamic') {
      b.writeln("    '$key': ${isReq ? encode(p, f) : f},");
    } else if (isIdentity(p)) {
      b.writeln("    '$key': ?$f,");
    } else {
      b.writeln("    if ($f case final v?) '$key': ${encode(p, 'v')},");
    }
  }
  b.writeln('  };');
  b.writeln();
  b.writeln(
    "  @override\n  String toString() => '$cls(\${jsonEncode(toJson())})';",
  );
  b.writeln('}');
  return b.toString();
}

// ---------------------------------------------------------------------------
// Operations

class Param {
  Param(this.json, this.location);
  final Map<String, dynamic> json;
  final String location; // path, query, body, formData
  String get name => json['name'] as String;
  late String dartName;
  bool get required =>
      json['required'] == true || location == 'path' || location == 'body';
}

class Operation {
  Operation(this.method, this.path, this.json);
  final String method;
  final String path;
  final Map<String, dynamic> json;
  String get operationId => json['operationId'] as String;
  late String group;
  late String scopeDefault;
  late String methodName;
  late List<Param> params;
}

List<Operation> collectOperations() {
  final ops = <Operation>[];
  final paths = spec['paths'] as Map<String, dynamic>;
  for (final entry in paths.entries) {
    final item = entry.value as Map<String, dynamic>;
    final shared = ((item['parameters'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
    for (final m in ['get', 'post', 'put', 'patch', 'delete']) {
      final opJson = item[m] as Map<String, dynamic>?;
      if (opJson == null) continue;
      final op = Operation(m.toUpperCase(), entry.key, opJson);
      final all = [
        ...shared,
        ...((opJson['parameters'] as List?) ?? const [])
            .cast<Map<String, dynamic>>(),
      ];
      op.params = [for (final p in all) Param(p, p['in'] as String)];
      ops.add(op);
    }
  }
  return ops;
}

bool isParam(String segment) => segment.startsWith('{');

/// (scope default group, resource segments)
(String, List<String>) splitPath(String path) {
  final seg = path.split('/').where((e) => e.isNotEmpty).toList();
  if (seg.isEmpty) return ('misc', const []);
  final first = seg.first;
  if (first == 'repos' && seg.length >= 3 && isParam(seg[1])) {
    return ('repos', seg.sublist(3));
  }
  if (first == 'orgs' && seg.length >= 2 && isParam(seg[1])) {
    return ('orgs', seg.sublist(2));
  }
  if (first == 'users' && seg.length >= 2 && isParam(seg[1])) {
    return ('users', seg.sublist(2));
  }
  if (first == 'user') return ('users', seg.sublist(1));
  if (first == 'admin') return ('admin', seg.sublist(1));
  if (first == 'repos' || first == 'repositories') return ('repos', const []);
  if (first == 'orgs') return ('orgs', const []);
  if (first == 'users') return ('users', const []);
  return ('misc', seg);
}

String groupName(String s) => s.replaceAll('-', '_').replaceAll('.', '_');

Map<String, List<Operation>> assignGroups(List<Operation> ops) {
  // 1. Parent resource per operation.
  final parents = <Operation, String>{};
  final subs = <Operation, String?>{};
  for (final op in ops) {
    final (scope, rest) = splitPath(op.path);
    op.scopeDefault = scope;
    final names = rest.where((e) => !isParam(e)).toList();
    parents[op] = names.isEmpty ? scope : groupName(names.first);
    subs[op] = names.length > 1 ? groupName(names[1]) : null;
  }
  final parentCount = <String, int>{};
  for (final p in parents.values) {
    parentCount[p] = (parentCount[p] ?? 0) + 1;
  }
  // 2. Split large parents by sub-resource; fold small sub-resources back.
  final subCount = <String, int>{};
  for (final op in ops) {
    final p = parents[op]!;
    final s = subs[op];
    if (s != null && parentCount[p]! > splitThreshold) {
      subCount['$p/$s'] = (subCount['$p/$s'] ?? 0) + 1;
    }
  }
  final grouped = <Operation, String>{};
  for (final op in ops) {
    final p = parents[op]!;
    final s = subs[op];
    if (s != null &&
        parentCount[p]! > splitThreshold &&
        subCount['$p/$s']! >= minGroupSize) {
      grouped[op] = s;
    } else {
      grouped[op] = p;
    }
  }
  // 3. Fold tiny groups into the scope's default group.
  final count = <String, int>{};
  for (final g in grouped.values) {
    count[g] = (count[g] ?? 0) + 1;
  }
  final result = <String, List<Operation>>{};
  for (final op in ops) {
    var g = grouped[op]!;
    if (count[g]! < minGroupSize) g = op.scopeDefault;
    op.group = g;
    result.putIfAbsent(g, () => []).add(op);
  }
  for (final list in result.values) {
    nameMethods(list);
  }
  return Map.fromEntries(
    result.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
}

void nameMethods(List<Operation> ops) {
  String full(Operation op) => ident(op.operationId);
  String short(Operation op) {
    final id = op.operationId;
    final m = RegExp(r'^([a-z]+)([A-Z].*)$').firstMatch(id);
    if (m != null && scopeWords.contains(m.group(1))) {
      return ident(m.group(2)!);
    }
    return full(op);
  }

  // Name by scope word from the path (`repoListLabels`, `orgListLabels`) when
  // the short names collide; fall back to the full operationId.
  String scoped(Operation op) {
    final word = switch (splitPath(op.path).$1) {
      'repos' => 'repo',
      'orgs' => 'org',
      'admin' => 'admin',
      'users' =>
        op.path.startsWith('/user/') || op.path == '/user' ? 'current' : 'user',
      _ => null,
    };
    final s = short(op);
    return word == null
        ? full(op)
        : ident('$word${s[0].toUpperCase()}${s.substring(1)}');
  }

  final level = <Operation, int>{for (final op in ops) op: 0};
  String nameOf(Operation op) => switch (level[op]!) {
    0 => short(op),
    1 => scoped(op),
    _ => full(op),
  };
  while (true) {
    final byName = <String, List<Operation>>{};
    for (final op in ops) {
      byName.putIfAbsent(nameOf(op), () => []).add(op);
    }
    final dups = byName.values
        .where((l) => l.length > 1)
        .expand((l) => l)
        .toList();
    if (dups.isEmpty) {
      for (final e in byName.entries) {
        e.value.single.methodName = e.key;
      }
      return;
    }
    for (final op in dups) {
      level[op] = level[op]! + 1;
    }
  }
}

// ---------------------------------------------------------------------------
// APIs

Map<String, dynamic>? resolveResponseSchema(
  String code,
  Map<String, dynamic> r,
) {
  var resp = r;
  String? name;
  if (resp.containsKey(r'$ref')) {
    name = resp[r'$ref'].toString().split('/').last;
    resp = (responses[name] as Map<String, dynamic>?) ?? const {};
  }
  final schema = resp['schema'] as Map<String, dynamic>?;
  if (schema != null) return schema;
  if (name != null && code != '204') {
    // Some responses describe their body only through `headers`; fall back to
    // the definition (or list of definitions) with the same name.
    if (definitions.containsKey(name)) {
      return {r'$ref': '#/definitions/$name'};
    }
    if (name.endsWith('List') &&
        definitions.containsKey(name.substring(0, name.length - 4))) {
      return {
        'type': 'array',
        'items': {
          r'$ref': '#/definitions/${name.substring(0, name.length - 4)}',
        },
      };
    }
    if (!const {'empty', 'string', 'boolean'}.contains(name)) {
      warnings.add('response $name ($code) has no schema; treated as void');
    }
  }
  return null;
}

enum Kind { json, text, bytes, none }

String generateApi(String group, List<Operation> ops) {
  final cls = '${pascal(group)}Api';
  final b = StringBuffer(header);
  b.writeln("import 'dart:typed_data';");
  b.writeln();
  b.writeln("import '../transport.dart';");
  b.writeln("import 'models.dart';");
  b.writeln();
  b.writeln('/// Operations on `$group` resources.');
  b.writeln('class $cls {');
  b.writeln('  final ForgejoTransport _transport;');
  b.writeln();
  b.writeln('  $cls(this._transport);');
  ops.sort((a, b) {
    final c = a.path.compareTo(b.path);
    return c != 0 ? c : a.method.compareTo(b.method);
  });
  for (final op in ops) {
    b.writeln();
    b.write(generateMethod(op));
  }
  b.writeln('}');
  return b.toString();
}

String generateMethod(Operation op) {
  final json = op.json;
  final globalProduces = ((spec['produces'] as List?) ?? const [])
      .cast<String>();
  final produces = ((json['produces'] as List?) ?? globalProduces)
      .cast<String>();
  final consumes = ((json['consumes'] as List?) ?? const []).cast<String>();

  // Parameter names.
  final used = <String>{};
  for (final p in op.params) {
    var n = p.location == 'body' ? 'body' : ident(p.name);
    if (used.contains(n)) n = '${n}Query';
    used.add(n);
    p.dartName = n;
  }
  final pathParams = op.params.where((p) => p.location == 'path').toList();
  final queryParams = op.params.where((p) => p.location == 'query').toList();
  final bodyParams = op.params.where((p) => p.location == 'body').toList();
  final formParams = op.params.where((p) => p.location == 'formData').toList();

  // Return type.
  final successCode =
      (json['responses'] as Map<String, dynamic>).keys
          .where((c) => c.startsWith('2'))
          .toList()
        ..sort();
  Map<String, dynamic>? schema;
  if (successCode.isNotEmpty) {
    final code = successCode.first;
    schema = resolveResponseSchema(
      code,
      (json['responses'] as Map<String, dynamic>)[code] as Map<String, dynamic>,
    );
  }
  var kind = Kind.json;
  if (schema == null) {
    kind = Kind.none;
  } else if (schema['type'] == 'file' ||
      (!produces.contains('application/json') &&
          produces.any(
            (p) =>
                p.contains('octet-stream') ||
                p.contains('zip') ||
                p.contains('gzip'),
          ))) {
    kind = Kind.bytes;
  } else if (!produces.contains('application/json') &&
      produces.any((p) => p.startsWith('text/') || p.contains('ndjson'))) {
    kind = Kind.text;
  }
  final String returnType = switch (kind) {
    Kind.none => 'void',
    Kind.bytes => 'Uint8List',
    Kind.text => 'String',
    Kind.json => dartType(schema),
  };

  // Signature.
  final positional = <String>[];
  final named = <String>[];
  for (final p in pathParams) {
    positional.add('${dartType(p.json)} ${p.dartName}');
  }
  for (final p in bodyParams) {
    final bodySchema = p.json['schema'] as Map<String, dynamic>?;
    final t = consumes.contains('text/plain') ? 'String' : dartType(bodySchema);
    if (p.required) {
      positional.add('$t ${p.dartName}');
    } else {
      named.add('${nullable(t)} ${p.dartName}');
    }
  }
  for (final p in [...queryParams, ...formParams]) {
    final t = p.location == 'formData' && p.json['type'] == 'file'
        ? 'ForgejoUpload'
        : dartType(p.json);
    if (p.required) {
      named.add('required $t ${p.dartName}');
    } else {
      named.add('${nullable(t)} ${p.dartName}');
    }
  }
  final sig = StringBuffer(positional.join(', '));
  if (named.isNotEmpty) {
    if (positional.isNotEmpty) sig.write(', ');
    sig.write('{${named.join(', ')}}');
  }

  // Body of the call.
  final pathExpr = op.path.replaceAllMapped(RegExp(r'\{([^}]+)\}'), (m) {
    final p = pathParams.firstWhere((p) => p.name == m.group(1));
    return '\${forgejoPathParam(${p.dartName})}';
  });
  final args = StringBuffer("'${op.method}', '$pathExpr'");
  if (queryParams.isNotEmpty) {
    args.write(', query: {');
    for (final p in queryParams) {
      args.write("'${p.name}': ${p.dartName}, ");
    }
    args.write('}');
  }
  if (bodyParams.isNotEmpty) {
    final p = bodyParams.first;
    final bodySchema = p.json['schema'] as Map<String, dynamic>?;
    if (consumes.contains('text/plain')) {
      args.write(', text: ${p.dartName}');
    } else {
      final value = p.required
          ? encode(bodySchema, p.dartName)
          : '${p.dartName} == null ? null : ${encode(bodySchema, p.dartName)}';
      args.write(', json: $value');
    }
  }
  if (formParams.isNotEmpty) {
    final files = formParams.where((p) => p.json['type'] == 'file').toList();
    final fields = formParams.where((p) => p.json['type'] != 'file').toList();
    if (fields.isNotEmpty) {
      args.write(', fields: {');
      for (final p in fields) {
        if (p.required) {
          args.write("'${p.name}': ${p.dartName}.toString(), ");
        } else {
          args.write(
            "if (${p.dartName} != null) '${p.name}': ${p.dartName}.toString(), ",
          );
        }
      }
      args.write('}');
    }
    if (files.isNotEmpty) {
      args.write(', files: {');
      for (final p in files) {
        if (p.required) {
          args.write("'${p.name}': ${p.dartName}, ");
        } else {
          args.write(
            "if (${p.dartName} != null) '${p.name}': ${p.dartName}!, ",
          );
        }
      }
      args.write('}');
    }
    if (fields.isEmpty) args.write(', fields: const {}');
  }
  final responseType = switch (kind) {
    Kind.none => 'ForgejoResponseType.none',
    Kind.bytes => 'ForgejoResponseType.bytes',
    Kind.text => 'ForgejoResponseType.text',
    Kind.json => null,
  };
  if (responseType != null) args.write(', responseType: $responseType');

  final b = StringBuffer();
  final summary = (json['summary'] as String?) ?? '';
  b.write(doc(summary));
  b.writeln('  ///');
  b.writeln('  /// `${op.method} ${op.path}`');
  if (json['deprecated'] == true) {
    b.writeln('  ///');
    b.writeln('  /// Deprecated in the Forgejo API.');
  }
  b.writeln('  Future<$returnType> ${op.methodName}($sig) async {');
  if (kind == Kind.none) {
    b.writeln('    await _transport.call($args);');
  } else if (kind == Kind.json) {
    b.writeln('    final r = await _transport.call($args);');
    b.writeln('    return ${decodeResponse(schema)};');
  } else {
    b.writeln('    final r = await _transport.call($args);');
    b.writeln('    return r as $returnType;');
  }
  b.writeln('  }');
  return b.toString();
}

/// Decodes the (possibly null) JSON response `r`.
///
/// Forgejo answers some empty collections with a JSON `null`.
String decodeResponse(Map<String, dynamic>? schema) {
  final t = dartType(schema);
  if (t == 'dynamic') return 'r';
  final decoded = decode(schema, 'r');
  if (t.startsWith('List<')) {
    return 'r == null ? <${t.substring(5, t.length - 1)}>[] : $decoded';
  }
  if (t.startsWith('Map<')) {
    final value = t.substring(t.indexOf(',') + 2, t.length - 1);
    return 'r == null ? <String, $value>{} : $decoded';
  }
  return decoded;
}

// ---------------------------------------------------------------------------

String generateBarrel(
  String version,
  Map<String, List<Operation>> groups,
  List<String> apiFiles,
) {
  final b = StringBuffer(header);
  b.writeln('// Generated from Forgejo $version swagger.v1.json.');
  b.writeln();
  b.writeln("import '../transport.dart';");
  for (final f in apiFiles) {
    b.writeln("import '$f';");
  }
  b.writeln();
  b.writeln("export 'models.dart';");
  for (final f in apiFiles) {
    b.writeln("export '$f';");
  }
  b.writeln();
  b.writeln(
    '/// Version of Forgejo whose API the generated code was built from.',
  );
  b.writeln("const forgejoApiVersion = '$version';");
  b.writeln();
  b.writeln('/// The API groups, available on `ForgejoClient`.');
  b.writeln('mixin ForgejoApis implements ForgejoTransport {');
  for (final g in groups.keys) {
    b.writeln(
      '  late final ${pascal(g)}Api ${ident(g)} = ${pascal(g)}Api(this);',
    );
  }
  b.writeln('}');
  return b.toString();
}

String generateOperations(Map<String, List<Operation>> groups) {
  final b = StringBuffer(header);
  b.writeln(
    '/// Every operation of the Forgejo API, as `(method, path, group,',
  );
  b.writeln(
    '/// Dart method name)`. Used by tooling such as `tool/api_coverage.dart`.',
  );
  b.writeln('const forgejoOperations = <(String, String, String, String)>[');
  final all = [
    for (final e in groups.entries)
      for (final op in e.value) (op.method, op.path, e.key, op.methodName),
  ]..sort((a, b) => '${a.$2} ${a.$1}'.compareTo('${b.$2} ${b.$1}'));
  for (final o in all) {
    b.writeln("  ('${o.$1}', '${o.$2}', '${o.$3}', '${o.$4}'),");
  }
  b.writeln('];');
  return b.toString();
}

const header = '''// GENERATED CODE - DO NOT MODIFY BY HAND.
// Generated by tool/generate.dart from tool/spec/swagger.v1.json.
// ignore_for_file: unintended_html_in_doc_comment, unnecessary_lambdas
// ignore_for_file: prefer_null_aware_operators, prefer_if_null_operators, unnecessary_brace_in_string_interps
// ignore_for_file: unnecessary_cast, unnecessary_non_null_assertion
// ignore_for_file: lines_longer_than_80_chars, unused_import

''';
