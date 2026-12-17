import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class LabelListCommand extends BaseCommand {
  @override
  final name = 'list';

  @override
  final description = 'List labels in a repository';

  LabelListCommand() {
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

    logVerbose('Fetching labels for $owner/$repo...');

    final labels = await paginate(
      (page, limit) =>
          client.labels.repoListLabels(owner, repo, page: page, limit: limit),
    ).toList();

    output(labels.map((l) => l.toJson()).toList(), (data) {
      final buffer = StringBuffer('Labels:\n');
      for (final label in labels) {
        buffer.writeln(
          '  ${label.id}: ${label.name} (#${label.color}) ${label.description != null ? '- ${label.description}' : ''}',
        );
      }
      return buffer.toString();
    });
  }
}
