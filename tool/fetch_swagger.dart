// Downloads the swagger.v1.json of a Forgejo release into tool/spec.
//
//   dart run tool/fetch_swagger.dart                  # latest release
//   dart run tool/fetch_swagger.dart --version 17.0.3 # a specific release
//
// The spec is served by a running instance, so this starts a throw-away
// instance of the requested version (downloading the binary if needed). Run
// `dart run tool/generate.dart` afterwards to regenerate the client.
import 'dart:convert';
import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:http/http.dart' as http;

Future<void> main(List<String> args) async {
  final i = args.indexOf('--version');
  final version = i >= 0 ? args[i + 1] : 'latest';

  final instance = await InstanceManager().createInstance(
    ForgejoInstanceConfig(
      version: version,
      adminUsername: 'spec-admin',
      adminPassword: 'spec-admin-password',
      adminEmail: 'spec@example.com',
    ),
  );
  try {
    await instance.waitUntilReady();

    final spec = await http.get(
      Uri.parse('${instance.baseUrl}/swagger.v1.json'),
    );
    if (spec.statusCode != 200) {
      throw ForgejoException(
        'Could not fetch swagger.v1.json',
        statusCode: spec.statusCode,
      );
    }
    final reported = await http.get(
      Uri.parse('${instance.baseUrl}/api/v1/version'),
    );
    final actual =
        (jsonDecode(reported.body) as Map<String, dynamic>)['version']
            as String;

    // Pretty-print so that spec updates produce reviewable diffs.
    final pretty = const JsonEncoder.withIndent(
      '  ',
    ).convert(jsonDecode(spec.body));
    File('tool/spec/swagger.v1.json').writeAsStringSync('$pretty\n');
    File('tool/spec/VERSION').writeAsStringSync('${actual.split('+').first}\n');
    stdout.writeln('Fetched the API of Forgejo $actual into tool/spec.');
  } finally {
    await instance.dispose();
  }
}
