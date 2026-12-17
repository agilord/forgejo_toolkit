import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class RepoListCommand extends BaseCommand {
  @override
  final name = 'list';

  @override
  final description = 'List repositories';

  @override
  Future<void> executeWith(ForgejoClient client) async {
    logVerbose('Fetching repository list...');

    final repos = await paginate(
      (page, limit) => client.repos.currentListRepos(page: page, limit: limit),
    ).toList();

    output(repos.map((r) => r.toJson()).toList(), (data) {
      final buffer = StringBuffer('Repositories:\n');
      for (final repo in repos) {
        buffer.writeln(
          '  ${repo.fullName} ${repo.private == true ? '[PRIVATE]' : '[PUBLIC]'}',
        );
      }
      return buffer.toString();
    });
  }
}
