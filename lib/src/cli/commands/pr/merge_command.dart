import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class PrMergeCommand extends BaseCommand {
  @override
  final name = 'merge';

  @override
  final description = 'Merge a pull request';

  PrMergeCommand() {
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

    logVerbose('Merging pull request #$number in $owner/$repo');

    await client.pulls.mergePullRequest(
      owner,
      repo,
      number,
      const MergePullRequestOption(do_: 'merge'),
    );

    log('Pull request #$number merged successfully');
  }
}
