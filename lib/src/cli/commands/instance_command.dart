import 'package:args/command_runner.dart';

import 'instance/create_command.dart';
import 'instance/start_command.dart';

/// Forgejo instance management commands
class InstanceCommand extends Command<int> {
  @override
  final name = 'instance';

  @override
  final description = 'Manage Forgejo instances';

  InstanceCommand() {
    addSubcommand(InstanceCreateCommand());
    addSubcommand(InstanceStartCommand());
  }
}
