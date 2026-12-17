import 'package:args/command_runner.dart' show UsageException;
import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class BackupExportCommand extends CliCommand {
  @override
  final name = 'export';

  @override
  final description = 'Export a single repository';

  BackupExportCommand() {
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
      help: 'Repository (owner/repo)',
    );

    argParser.addOption(
      'output',
      abbr: 'o',
      mandatory: true,
      help: 'Output directory for export file',
    );
  }

  @override
  Future<void> execute() async {
    final dataDir = argResults!['data-dir'] as String;
    final repoParts = (argResults!['repo'] as String).split('/');
    final output = argResults!['output'] as String;

    if (repoParts.length != 2) {
      throw UsageException('Repository must be in format owner/repo', usage);
    }

    final owner = repoParts[0];
    final repo = repoParts[1];

    out.writeln('Exporting repository $owner/$repo...');

    final backupManager = BackupManager();
    final exportFile = await backupManager.exportRepository(
      dataDir,
      owner,
      repo,
      output,
    );

    out.writeln('Repository exported successfully: $exportFile');
  }
}
