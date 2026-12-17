import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class LabelCreateCommand extends BaseCommand {
  @override
  final name = 'create';

  @override
  final description = 'Create a label in a repository';

  LabelCreateCommand() {
    argParser.addOption(
      'repo',
      abbr: 'r',
      mandatory: true,
      help: 'Repository (owner/repo)',
    );

    argParser.addOption('name', abbr: 'n', mandatory: true, help: 'Label name');

    argParser.addOption(
      'color',
      abbr: 'c',
      mandatory: true,
      help: 'Label color (hex code without #, e.g., ff0000)',
    );

    argParser.addOption('description', abbr: 'd', help: 'Label description');
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);

    logVerbose('Creating label: ${argResults!['name']}');

    final label = await client.labels.repoCreateLabel(
      owner,
      repo,
      CreateLabelOption(
        name: argResults!['name'] as String,
        color: argResults!['color'] as String,
        description: argResults!['description'] as String?,
      ),
    );

    output(
      label.toJson(),
      (data) =>
          '''
Label created successfully!
  Name: ${label.name}
  Color: #${label.color}
  Description: ${label.description ?? 'N/A'}
  ID: ${label.id}
''',
    );
  }
}
