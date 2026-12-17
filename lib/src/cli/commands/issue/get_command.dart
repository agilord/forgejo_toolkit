import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class IssueGetCommand extends BaseCommand {
  @override
  final name = 'get';

  @override
  final description = 'Get issue details';

  IssueGetCommand() {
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

    logVerbose('Fetching issue #$number from $owner/$repo');

    final issue = await client.issues.getIssue(owner, repo, number);

    output(
      issue.toJson(),
      (data) =>
          '''
Issue #${issue.number}: ${issue.title}
  State: ${issue.state}
  Created: ${issue.createdAt}
  Updated: ${issue.updatedAt}
  Body:
${issue.body ?? '(no description)'}
''',
    );
  }
}
