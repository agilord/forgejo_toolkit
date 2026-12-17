import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class PrClearLabelsCommand extends BaseCommand {
  @override
  final name = 'clear-labels';

  @override
  final description = 'Remove all labels from a pull request';

  PrClearLabelsCommand() {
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
      help: 'Pull request number',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);
    final number = intArg('number');

    logVerbose('Clearing all labels from PR #$number');
    await client.labels.clearLabels(
      owner,
      repo,
      number,
      const DeleteLabelsOption(),
    );

    log('All labels cleared successfully');
  }
}
