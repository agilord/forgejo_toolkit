import 'package:args/command_runner.dart';

import 'label/create_command.dart';
import 'label/delete_command.dart';
import 'label/get_command.dart';
import 'label/list_command.dart';
import 'label/update_command.dart';

/// Repository label management commands
class LabelCommand extends Command<int> {
  @override
  final name = 'label';

  @override
  final description = 'Manage repository labels';

  LabelCommand() {
    addSubcommand(LabelCreateCommand());
    addSubcommand(LabelListCommand());
    addSubcommand(LabelGetCommand());
    addSubcommand(LabelUpdateCommand());
    addSubcommand(LabelDeleteCommand());
  }
}
