import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class RepoDeleteCommand extends BaseCommand {
  @override
  final name = 'delete';

  @override
  final description = 'Delete a repository';

  RepoDeleteCommand() {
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

    logVerbose('Deleting repository: $owner/$repo');

    await client.repos.delete(owner, repo);

    log('Repository deleted successfully: $owner/$repo');
  }
}
