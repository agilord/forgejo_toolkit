import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class LabelGetCommand extends BaseCommand {
  @override
  final name = 'get';

  @override
  final description = 'Get label details';

  LabelGetCommand() {
    argParser.addOption(
      'repo',
      abbr: 'r',
      mandatory: true,
      help: 'Repository (owner/repo)',
    );

    argParser.addOption('id', abbr: 'i', mandatory: true, help: 'Label ID');
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);
    final id = intArg('id');

    logVerbose('Fetching label $id from $owner/$repo');

    final label = await client.labels.repoGetLabel(owner, repo, id);

    output(
      label.toJson(),
      (data) =>
          '''
Label: ${label.name}
  ID: ${label.id}
  Color: #${label.color}
  Description: ${label.description ?? 'N/A'}
''',
    );
  }
}
