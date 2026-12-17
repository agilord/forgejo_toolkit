import 'dart:io';

import 'package:args/command_runner.dart';
import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class InstanceCreateCommand extends CliCommand {
  @override
  final name = 'create';

  @override
  final description = 'Create and start a new Forgejo instance';

  InstanceCreateCommand() {
    argParser.addOption(
      'version',
      help: 'Forgejo version to use',
      defaultsTo: 'latest',
    );

    argParser.addOption('port', help: 'Port to run on (default: a free one)');

    argParser.addOption(
      'data-dir',
      help: 'Data directory (default: temporary directory)',
    );

    argParser.addOption(
      'admin-username',
      help: 'Admin username ("admin" is reserved by Forgejo)',
      defaultsTo: 'forgejo-admin',
    );

    argParser.addOption(
      'admin-password',
      help:
          'Admin password (or set FORGEJO_ADMIN_PASSWORD; '
          'default: randomly generated, see --show-password)',
    );

    argParser.addFlag(
      'show-password',
      negatable: false,
      help: 'Print the admin password (needed to see a generated one)',
    );

    argParser.addOption(
      'database-url',
      help:
          'Use an existing PostgreSQL database, '
          'postgres://user:password@host[:port]/name '
          '(or set FORGEJO_DATABASE_URL; default: SQLite in the data directory)',
    );

    argParser.addOption(
      'admin-email',
      help: 'Admin email',
      defaultsTo: 'admin@example.com',
    );
  }

  @override
  Future<void> execute() async {
    final manager = InstanceManager();
    try {
      final given =
          argResults!['admin-password'] as String? ??
          Platform.environment['FORGEJO_ADMIN_PASSWORD'];
      final showPassword = argResults!['show-password'] == true;
      if (given == null && !showPassword) {
        throw UsageException(
          'No admin password given, and a generated one would never be shown. '
          'Pass --admin-password (or set FORGEJO_ADMIN_PASSWORD), '
          'or pass --show-password to print a generated one.',
          usage,
        );
      }
      final password = given ?? generatePassword();
      final databaseUrl =
          argResults!['database-url'] as String? ??
          Platform.environment['FORGEJO_DATABASE_URL'];
      final ForgejoDatabase database;
      try {
        database = databaseUrl == null
            ? const ForgejoDatabase.sqlite()
            : ForgejoDatabase.parse(databaseUrl);
      } on FormatException catch (e) {
        throw UsageException('Invalid --database-url: ${e.message}', usage);
      }
      final config = ForgejoInstanceConfig(
        database: database,
        version: argResults!['version'] as String,
        port: optionalIntArg('port') ?? 0,
        dataDir: argResults!['data-dir'] as String?,
        adminUsername: argResults!['admin-username'] as String,
        adminPassword: password,
        adminEmail: argResults!['admin-email'] as String,
      );

      out.writeln('Creating Forgejo instance...');
      final instance = await manager.createInstance(config);
      try {
        out.writeln('''
Forgejo instance created and started successfully!
  URL: ${instance.baseUrl}
  Port: ${instance.port}
  Data directory: ${instance.dataDir}
  Admin username: ${config.adminUsername}
  Admin password: ${showPassword ? config.adminPassword : '(not shown)'}

Press Ctrl-C to stop it.
''');
        await waitForShutdown();
        out.writeln('Stopping Forgejo instance...');
      } finally {
        await instance.dispose();
      }
    } finally {
      manager.dispose();
    }
  }
}
