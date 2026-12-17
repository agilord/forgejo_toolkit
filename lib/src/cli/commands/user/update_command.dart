import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class UserUpdateCommand extends BaseCommand {
  @override
  final name = 'update';

  @override
  final description = 'Update user information (admin only)';

  UserUpdateCommand() {
    argParser.addOption(
      'username',
      abbr: 'u',
      mandatory: true,
      help: 'Username to update',
    );

    argParser.addOption('email', help: 'New email address');

    argParser.addOption('full-name', help: 'New full name');

    argParser.addOption('password', abbr: 'p', help: 'New password');
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final username = argResults!['username'] as String;

    logVerbose('Updating user: $username');

    final user = await client.users.editUser(
      username,
      EditUserOption(
        email: argResults!['email'] as String?,
        fullName: argResults!['full-name'] as String?,
        password: argResults!['password'] as String?,
      ),
    );

    output(
      user.toJson(),
      (data) =>
          '''
User updated successfully!
  Username: ${user.login}
  Email: ${user.email}
  Full Name: ${user.fullName ?? 'N/A'}
  Admin: ${user.isAdmin ?? false}
''',
    );
  }
}
