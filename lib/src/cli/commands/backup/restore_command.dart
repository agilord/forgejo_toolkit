import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class BackupRestoreCommand extends CliCommand {
  @override
  final name = 'restore';

  @override
  final description = 'Restore a Forgejo instance from backup';

  BackupRestoreCommand() {
    argParser.addOption(
      'backup-file',
      abbr: 'b',
      mandatory: true,
      help: 'Backup file to restore from',
    );

    argParser.addOption(
      'target-dir',
      abbr: 't',
      mandatory: true,
      help: 'Target directory for restoration',
    );

    argParser.addFlag(
      'overwrite',
      negatable: false,
      help: 'Replace existing files instead of failing',
    );
  }

  @override
  Future<void> execute() async {
    final backupFile = argResults!['backup-file'] as String;
    final targetDir = argResults!['target-dir'] as String;

    out.writeln('Restoring from $backupFile to $targetDir...');

    final backupManager = BackupManager();
    await backupManager.restore(
      backupFile,
      targetDir,
      overwrite: argResults!['overwrite'] == true,
    );

    out.writeln('Backup restored successfully');
  }
}
