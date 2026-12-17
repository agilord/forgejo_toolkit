import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class RepoGetCommand extends BaseCommand {
  @override
  final name = 'get';

  @override
  final description = 'Get repository details';

  RepoGetCommand() {
    argParser.addOption(
      'repo',
      abbr: 'r',
      mandatory: true,
      help: 'Repository (owner/repo)',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);

    logVerbose('Fetching repository: $owner/$repo');

    final repository = await client.repos.get(owner, repo);

    output(
      repository.toJson(),
      (data) =>
          '''
Repository: ${repository.fullName}
  ID: ${repository.id}
  Description: ${repository.description ?? 'N/A'}
  Private: ${repository.private}
  URL: ${repository.htmlUrl}
  Clone URL: ${repository.cloneUrl}
  Created: ${repository.createdAt}
  Updated: ${repository.updatedAt}
''',
    );
  }
}
