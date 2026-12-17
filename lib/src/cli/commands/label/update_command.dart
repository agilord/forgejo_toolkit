import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class LabelUpdateCommand extends BaseCommand {
  @override
  final name = 'update';

  @override
  final description = 'Update a label';

  LabelUpdateCommand() {
    argParser.addOption(
      'repo',
      abbr: 'r',
      mandatory: true,
      help: 'Repository (owner/repo)',
    );

    argParser.addOption('id', abbr: 'i', mandatory: true, help: 'Label ID');

    argParser.addOption('name', abbr: 'n', help: 'New label name');

    argParser.addOption(
      'color',
      abbr: 'c',
      help: 'New label color (hex code without #)',
    );

    argParser.addOption(
      'description',
      abbr: 'd',
      help: 'New label description',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);
    final id = intArg('id');

    logVerbose('Updating label $id');

    final label = await client.labels.repoEditLabel(
      owner,
      repo,
      id,
      EditLabelOption(
        name: argResults!['name'] as String?,
        color: argResults!['color'] as String?,
        description: argResults!['description'] as String?,
      ),
    );

    output(
      label.toJson(),
      (data) =>
          '''
Label updated successfully!
  Name: ${label.name}
  Color: #${label.color}
  Description: ${label.description ?? 'N/A'}
''',
    );
  }
}
