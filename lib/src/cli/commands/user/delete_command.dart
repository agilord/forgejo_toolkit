import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class UserDeleteCommand extends BaseCommand {
  @override
  final name = 'delete';

  @override
  final description = 'Delete a user (admin only)';

  UserDeleteCommand() {
    argParser.addOption(
      'username',
      abbr: 'u',
      mandatory: true,
      help: 'Username to delete',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final username = argResults!['username'] as String;

    logVerbose('Deleting user: $username');

    await client.users.deleteUser(username);

    log('User deleted successfully: $username');
  }
}
