import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class RepoCreateCommand extends BaseCommand {
  @override
  final name = 'create';

  @override
  final description = 'Create a new repository';

  RepoCreateCommand() {
    argParser.addOption(
      'name',
      abbr: 'n',
      mandatory: true,
      help: 'Repository name',
    );

    argParser.addOption(
      'description',
      abbr: 'd',
      help: 'Repository description',
    );

    argParser.addFlag(
      'private',
      negatable: false,
      help: 'Make repository private',
    );

    argParser.addFlag(
      'auto-init',
      negatable: false,
      help: 'Initialize with README',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    logVerbose('Creating repository: ${argResults!['name']}');

    final repo = await client.repos.createCurrentUserRepo(
      CreateRepoOption(
        name: argResults!['name'] as String,
        description: argResults!['description'] as String?,
        private: argResults!['private'] == true,
        autoInit: argResults!['auto-init'] == true,
      ),
    );

    output(
      repo.toJson(),
      (data) =>
          '''
Repository created successfully!
  Name: ${repo.name}
  Full Name: ${repo.fullName}
  URL: ${repo.htmlUrl}
  Private: ${repo.private}
  Clone URL: ${repo.cloneUrl}
''',
    );
  }
}
