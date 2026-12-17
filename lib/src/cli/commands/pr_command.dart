import 'package:args/command_runner.dart';

import 'pr/add_label_command.dart';
import 'pr/clear_labels_command.dart';
import 'pr/close_command.dart';
import 'pr/create_command.dart';
import 'pr/list_command.dart';
import 'pr/merge_command.dart';
import 'pr/remove_label_command.dart';

/// Pull request management commands
class PrCommand extends Command<int> {
  @override
  final name = 'pr';

  @override
  final description = 'Manage pull requests';

  PrCommand() {
    addSubcommand(PrCreateCommand());
    addSubcommand(PrListCommand());
    addSubcommand(PrMergeCommand());
    addSubcommand(PrCloseCommand());
    addSubcommand(PrAddLabelCommand());
    addSubcommand(PrRemoveLabelCommand());
    addSubcommand(PrClearLabelsCommand());
  }
}
