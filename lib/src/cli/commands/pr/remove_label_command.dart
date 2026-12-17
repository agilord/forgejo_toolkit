import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class PrRemoveLabelCommand extends BaseCommand {
  @override
  final name = 'remove-label';

  @override
  final description = 'Remove a label from a pull request';

  PrRemoveLabelCommand() {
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
      help: 'Pull request number',
    );

    argParser.addOption(
      'label',
      abbr: 'l',
      mandatory: true,
      help: 'Label ID or name to remove',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);
    final number = intArg('number');
    final labelArg = argResults!['label'] as String;
    final labelIds = await resolveLabelIds(client, owner, repo, [labelArg]);
    final labelId = labelIds.first;

    logVerbose('Removing label $labelId from PR #$number');
    await client.labels.removeLabel(
      owner,
      repo,
      number,
      '$labelId',
      const DeleteLabelsOption(),
    );

    log('Label removed successfully');
  }
}
