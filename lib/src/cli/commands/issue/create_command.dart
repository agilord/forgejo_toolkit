import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class IssueCreateCommand extends BaseCommand {
  @override
  final name = 'create';

  @override
  final description = 'Create a new issue';

  IssueCreateCommand() {
    argParser.addOption(
      'repo',
      abbr: 'r',
      mandatory: true,
      help: 'Repository (owner/repo)',
    );

    argParser.addOption(
      'title',
      abbr: 't',
      mandatory: true,
      help: 'Issue title',
    );

    argParser.addOption('body', abbr: 'b', help: 'Issue body/description');

    argParser.addMultiOption(
      'labels',
      abbr: 'l',
      help: 'Label IDs or names (can be specified multiple times)',
    );

    argParser.addOption('milestone', abbr: 'm', help: 'Milestone ID');
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);

    logVerbose('Creating issue in $owner/$repo');
    final labelArgs = argResults!['labels'] as List<String>;
    final labelIds = await resolveLabelIds(client, owner, repo, labelArgs);

    final milestoneId = optionalIntArg('milestone');

    final issue = await client.issues.createIssue(
      owner,
      repo,
      CreateIssueOption(
        title: argResults!['title'] as String,
        body: argResults!['body'] as String?,
        labels: labelIds.isNotEmpty ? labelIds : null,
        milestone: milestoneId,
      ),
    );

    output(
      issue.toJson(),
      (data) =>
          '''
Issue created successfully!
  Number: #${issue.number}
  Title: ${issue.title}
  State: ${issue.state}
''',
    );
  }
}
