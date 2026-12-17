import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class PrListCommand extends BaseCommand {
  @override
  final name = 'list';

  @override
  final description = 'List pull requests in a repository';

  PrListCommand() {
    argParser.addOption(
      'repo',
      abbr: 'r',
      mandatory: true,
      help: 'Repository (owner/repo)',
    );

    argParser.addOption(
      'state',
      abbr: 's',
      help: 'Filter by state (open, closed, all)',
      defaultsTo: 'open',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);
    final state = argResults!['state'] as String;

    logVerbose('Fetching pull requests from $owner/$repo (state: $state)');

    final prs = await paginate(
      (page, limit) => client.pulls.listPullRequests(
        owner,
        repo,
        state: state,
        page: page,
        limit: limit,
      ),
    ).toList();

    output(prs.map((pr) => pr.toJson()).toList(), (data) {
      final buffer = StringBuffer('Pull Requests:\n');
      for (final pr in prs) {
        buffer.writeln(
          '  #${pr.number}: ${pr.title} [${pr.state?.toUpperCase()}] ${pr.head?.ref} -> ${pr.base?.ref}',
        );
      }
      return buffer.toString();
    });
  }
}
