import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class IssueCommentCommand extends BaseCommand {
  @override
  final name = 'comment';

  @override
  final description = 'Add a comment to an issue';

  IssueCommentCommand() {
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

    argParser.addOption(
      'body',
      abbr: 'b',
      mandatory: true,
      help: 'Comment text',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);
    final number = intArg('number');

    logVerbose('Adding comment to issue #$number');

    final comment = await client.comments.createComment(
      owner,
      repo,
      number,
      CreateIssueCommentOption(body: argResults!['body'] as String),
    );

    output(
      comment.toJson(),
      (data) =>
          '''
Comment added successfully!
  ID: ${comment.id}
  Created: ${comment.createdAt}
''',
    );
  }
}
