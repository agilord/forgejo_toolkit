import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class BackupCreateCommand extends CliCommand {
  @override
  final name = 'create';

  @override
  final description = 'Create a backup of a Forgejo instance';

  BackupCreateCommand() {
    argParser.addOption(
      'data-dir',
      abbr: 'd',
      mandatory: true,
      help: 'Data directory to backup',
    );

    argParser.addOption(
      'output',
      abbr: 'o',
      mandatory: true,
      help: 'Output directory for backup file',
    );
  }

  @override
  Future<void> execute() async {
    final dataDir = argResults!['data-dir'] as String;
    final output = argResults!['output'] as String;

    out.writeln('Creating backup of $dataDir...');

    final backupManager = BackupManager();
    final backupFile = await backupManager.backup(dataDir, output);

    out.writeln('Backup created successfully: $backupFile');

    final database = await backupManager.externalDatabase(dataDir);
    if (database != null) {
      err.writeln(
        'Warning: the $database database is NOT part of this backup. '
        'Back it up separately (e.g. pg_dump).',
      );
    }
  }
}
