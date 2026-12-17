import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class UserCreateCommand extends BaseCommand {
  @override
  final name = 'create';

  @override
  final description = 'Create a new user (admin only)';

  UserCreateCommand() {
    argParser.addOption(
      'username',
      abbr: 'u',
      mandatory: true,
      help: 'Username for the new user',
    );

    argParser.addOption(
      'email',
      abbr: 'e',
      mandatory: true,
      help: 'Email address',
    );

    argParser.addOption(
      'password',
      abbr: 'p',
      mandatory: true,
      help: 'Password for the new user',
    );

    argParser.addOption('full-name', help: 'Full name');

    argParser.addFlag(
      'must-change-password',
      defaultsTo: true,
      help: 'Require password change on first login',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    logVerbose('Creating user: ${argResults!['username']}');

    final user = await client.users.createUser(
      CreateUserOption(
        username: argResults!['username'] as String,
        email: argResults!['email'] as String,
        password: argResults!['password'] as String,
        fullName: argResults!['full-name'] as String?,
        mustChangePassword: argResults!['must-change-password'] == true,
      ),
    );

    output(
      user.toJson(),
      (data) =>
          '''
User created successfully!
  Username: ${user.login}
  Email: ${user.email}
  Full Name: ${user.fullName ?? 'N/A'}
  Admin: ${user.isAdmin ?? false}
  ID: ${user.id}
''',
    );
  }
}
