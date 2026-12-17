import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class InstanceStartCommand extends CliCommand {
  @override
  final name = 'start';

  @override
  final description = 'Start an existing Forgejo instance';

  InstanceStartCommand() {
    argParser.addOption(
      'data-dir',
      help: 'Data directory (required)',
      mandatory: true,
    );

    argParser.addOption(
      'version',
      help: 'Forgejo version to use',
      defaultsTo: 'latest',
    );
  }

  @override
  Future<void> execute() async {
    final manager = InstanceManager();
    try {
      final config = ForgejoStartConfig(
        dataDir: argResults!['data-dir'] as String,
        version: argResults!['version'] as String,
      );

      out.writeln('Starting existing Forgejo instance...');
      final instance = await manager.startInstance(config);
      try {
        out.writeln('''
Forgejo instance started successfully!
  URL: ${instance.baseUrl}
  Port: ${instance.port}
  Data directory: ${instance.dataDir}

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
