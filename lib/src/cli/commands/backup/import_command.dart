import 'package:args/command_runner.dart' show UsageException;
import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class BackupImportCommand extends CliCommand {
  @override
  final name = 'import';

  @override
  final description = 'Import a repository from backup';

  BackupImportCommand() {
    argParser.addOption(
      'import-file',
      abbr: 'i',
      mandatory: true,
      help: 'Repository export file to import',
    );

    argParser.addOption(
      'data-dir',
      abbr: 'd',
      mandatory: true,
      help: 'Forgejo data directory',
    );

    argParser.addOption(
      'repo',
      abbr: 'r',
      mandatory: true,
      help: 'Target repository (owner/repo)',
    );

    argParser.addFlag(
      'overwrite',
      negatable: false,
      help: 'Replace existing files instead of failing',
    );
  }

  @override
  Future<void> execute() async {
    final importFile = argResults!['import-file'] as String;
    final dataDir = argResults!['data-dir'] as String;
    final repoParts = (argResults!['repo'] as String).split('/');

    if (repoParts.length != 2) {
      throw UsageException('Repository must be in format owner/repo', usage);
    }

    final owner = repoParts[0];
    final repo = repoParts[1];

    out.writeln('Importing repository to $owner/$repo...');

    final backupManager = BackupManager();
    await backupManager.importRepository(
      importFile,
      dataDir,
      owner,
      repo,
      overwrite: argResults!['overwrite'] == true,
    );

    out.writeln('Repository imported successfully');
  }
}
