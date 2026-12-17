import 'package:args/command_runner.dart';

import 'repo/create_command.dart';
import 'repo/delete_command.dart';
import 'repo/get_command.dart';
import 'repo/list_command.dart';

/// Repository management commands
class RepoCommand extends Command<int> {
  @override
  final name = 'repo';

  @override
  final description = 'Manage repositories';

  RepoCommand() {
    addSubcommand(RepoCreateCommand());
    addSubcommand(RepoListCommand());
    addSubcommand(RepoGetCommand());
    addSubcommand(RepoDeleteCommand());
  }
}
