import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class IssueListCommand extends BaseCommand {
  @override
  final name = 'list';

  @override
  final description = 'List issues in a repository';

  IssueListCommand() {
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

    logVerbose('Fetching issues from $owner/$repo (state: $state)');

    final issues = await paginate(
      (page, limit) => client.issues.listIssues(
        owner,
        repo,
        state: state,
        page: page,
        limit: limit,
      ),
    ).toList();

    output(issues.map((i) => i.toJson()).toList(), (data) {
      final buffer = StringBuffer('Issues:\n');
      for (final issue in issues) {
        buffer.writeln(
          '  #${issue.number}: ${issue.title} [${issue.state?.toUpperCase()}]',
        );
      }
      return buffer.toString();
    });
  }
}
