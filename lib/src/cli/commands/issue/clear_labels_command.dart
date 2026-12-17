import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class IssueClearLabelsCommand extends BaseCommand {
  @override
  final name = 'clear-labels';

  @override
  final description = 'Remove all labels from an issue';

  IssueClearLabelsCommand() {
    argParser.addOption(
      'repo',
      abbr: 'r',
      mandatory: true,
      help: 'Repository (owner/repo)',
    );

    argParser.addOption(
      'number',
      abbr: 'n',
      mandatory: true,
      help: 'Issue number',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);
    final number = intArg('number');

    logVerbose('Clearing all labels from issue #$number');

    await client.labels.clearLabels(
      owner,
      repo,
      number,
      const DeleteLabelsOption(),
    );

    log('All labels cleared successfully');
  }
}
