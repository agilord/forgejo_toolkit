import 'package:args/command_runner.dart';
import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class PrAddLabelCommand extends BaseCommand {
  @override
  final name = 'add-label';

  @override
  final description = 'Add labels to a pull request';

  PrAddLabelCommand() {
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

    argParser.addMultiOption(
      'labels',
      abbr: 'l',
      help: 'Label IDs or names to add (can be specified multiple times)',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final (owner, repo) = parseRepo(argResults!['repo'] as String);
    final number = intArg('number');

    final labelArgs = argResults!['labels'] as List<String>;
    if (labelArgs.isEmpty) {
      throw UsageException('At least one label must be specified', usage);
    }
    final labelIds = await resolveLabelIds(client, owner, repo, labelArgs);

    logVerbose('Adding ${labelIds.length} label(s) to PR #$number');
    final labels = await client.labels.addLabel(
      owner,
      repo,
      number,
      IssueLabelsOption(labels: labelIds),
    );

    output(labels.map((l) => l.toJson()).toList(), (data) {
      final buffer = StringBuffer('Labels added successfully!\n');
      for (final label in labels) {
        buffer.writeln('  - ${label.name} (#${label.color})');
      }
      return buffer.toString();
    });
  }
}
