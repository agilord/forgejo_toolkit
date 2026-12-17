import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class LabelDeleteCommand extends BaseCommand {
  @override
  final name = 'delete';

  @override
  final description = 'Delete a label';

  LabelDeleteCommand() {
    argParser.addOption(
      'repo',
      abbr: 'r',
      mandatory: true,
      help: 'Repository (owner/repo)',
    );

    argParser.addOption('id', abbr: 'i', mandatory: true, help: 'Label ID');
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);
    final id = intArg('id');

    logVerbose('Deleting label $id');

    await client.labels.repoDeleteLabel(owner, repo, id);

    log('Label deleted successfully');
  }
}
