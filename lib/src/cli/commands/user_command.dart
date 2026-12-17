import 'package:args/command_runner.dart';

import 'user/create_command.dart';
import 'user/delete_command.dart';
import 'user/get_command.dart';
import 'user/list_command.dart';
import 'user/update_command.dart';

/// User management commands (admin only)
class UserCommand extends Command<int> {
  @override
  final name = 'user';

  @override
  final description = 'Manage users (admin only)';

  UserCommand() {
    addSubcommand(UserCreateCommand());
    addSubcommand(UserListCommand());
    addSubcommand(UserGetCommand());
    addSubcommand(UserUpdateCommand());
    addSubcommand(UserDeleteCommand());
  }
}
