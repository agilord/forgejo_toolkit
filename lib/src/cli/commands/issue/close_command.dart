import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class IssueCloseCommand extends BaseCommand {
  @override
  final name = 'close';

  @override
  final description = 'Close an issue';

  IssueCloseCommand() {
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

    logVerbose('Closing issue #$number in $owner/$repo');

    await client.issues.editIssue(
      owner,
      repo,
      number,
      const EditIssueOption(state: 'closed'),
    );

    log('Issue #$number closed successfully');
  }
}
