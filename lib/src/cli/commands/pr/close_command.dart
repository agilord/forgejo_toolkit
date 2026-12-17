import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class PrCloseCommand extends BaseCommand {
  @override
  final name = 'close';

  @override
  final description = 'Close a pull request';

  PrCloseCommand() {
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

    logVerbose('Closing pull request #$number in $owner/$repo');

    await client.pulls.editPullRequest(
      owner,
      repo,
      number,
      const EditPullRequestOption(state: 'closed'),
    );

    log('Pull request #$number closed successfully');
  }
}
