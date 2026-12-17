import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class PrCreateCommand extends BaseCommand {
  @override
  final name = 'create';

  @override
  final description = 'Create a new pull request';

  PrCreateCommand() {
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
      help: 'Pull request title',
    );

    argParser.addOption('head', mandatory: true, help: 'Head branch (source)');

    argParser.addOption('base', mandatory: true, help: 'Base branch (target)');

    argParser.addOption(
      'body',
      abbr: 'b',
      help: 'Pull request body/description',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);

    logVerbose('Creating pull request in $owner/$repo');

    final pr = await client.pulls.createPullRequest(
      owner,
      repo,
      CreatePullRequestOption(
        title: argResults!['title'] as String,
        head: argResults!['head'] as String,
        base: argResults!['base'] as String,
        body: argResults!['body'] as String?,
      ),
    );

    output(
      pr.toJson(),
      (data) =>
          '''
Pull request created successfully!
  Number: #${pr.number}
  Title: ${pr.title}
  State: ${pr.state}
  Head: ${pr.head?.ref}
  Base: ${pr.base?.ref}
''',
    );
  }
}
