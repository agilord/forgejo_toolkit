@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

import 'package:forgejo_toolkit/src/instance/port_finder.dart';

import 'helpers/test_instance.dart';

/// Runs Forgejo against a throw-away PostgreSQL container (needs `docker`).
void main() {
  late String container;
  late int pgPort;
  late bool hasDocker;

  Future<ProcessResult> docker(List<String> args) =>
      Process.run('docker', args);

  setUpAll(() async {
    try {
      hasDocker = (await docker(['version'])).exitCode == 0;
    } catch (_) {
      hasDocker = false;
    }
    if (!hasDocker) return;
    pgPort = await PortFinder.findAvailablePort();
    final run = await docker([
      'run',
      '-d',
      '--rm',
      '-e',
      'POSTGRES_PASSWORD=pg-secret',
      '-e',
      'POSTGRES_DB=forgejo',
      '-p',
      '127.0.0.1:$pgPort:5432',
      'postgres:17-alpine',
    ]);
    if (run.exitCode != 0) fail('docker run failed: ${run.stderr}');
    container = run.stdout.toString().trim();
    // The image restarts the server once after initialization, so wait for
    // a successful query rather than for `pg_isready`.
    for (var i = 0; i < 60; i++) {
      final r = await docker([
        'exec',
        container,
        'psql',
        '-U',
        'postgres',
        '-d',
        'forgejo',
        '-tAc',
        'select 1',
      ]);
      if (r.exitCode == 0) return;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    fail('postgres did not become ready');
  });

  tearDownAll(() async {
    if (hasDocker) await docker(['rm', '-f', container]);
  });

  test('instance on PostgreSQL', () async {
    if (!hasDocker) {
      markTestSkipped('docker is not available');
      return;
    }
    final instance = await InstanceManager().createInstance(
      ForgejoInstanceConfig(
        adminUsername: 'forgejo-admin',
        adminPassword: 'admin123',
        database: ForgejoDatabase.postgres(
          port: pgPort,
          name: 'forgejo',
          user: 'postgres',
          password: 'pg-secret',
        ),
      ),
    );
    addTearDown(instance.dispose);
    final client = TestInstanceHelper.createClient(instance);
    addTearDown(client.dispose);

    final repo = await client.repos.createCurrentUserRepo(
      const CreateRepoOption(name: 'pg-repo', autoInit: true),
    );
    expect(repo.fullName, 'forgejo-admin/pg-repo');

    // The data is in PostgreSQL, not in a SQLite file.
    expect(File('${instance.dataDir}/forgejo.db').existsSync(), isFalse);
    final count = await docker([
      'exec',
      container,
      'psql',
      '-U',
      'postgres',
      '-d',
      'forgejo',
      '-tAc',
      "select count(*) from repository where name = 'pg-repo'",
    ]);
    expect(count.stdout.toString().trim(), '1');

    expect(
      await BackupManager().externalDatabase(instance.dataDir),
      'postgres',
    );
  });
}
