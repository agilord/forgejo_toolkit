import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class UserGetCommand extends BaseCommand {
  @override
  final name = 'get';

  @override
  final description = 'Get user details';

  UserGetCommand() {
    argParser.addOption(
      'username',
      abbr: 'u',
      mandatory: true,
      help: 'Username to retrieve',
    );
  }

  @override
  Future<void> executeWith(ForgejoClient client) async {
    final username = argResults!['username'] as String;

    logVerbose('Fetching user: $username');

    final user = await client.users.get(username);

    output(
      user.toJson(),
      (data) =>
          '''
User: ${user.login}
  ID: ${user.id}
  Email: ${user.email}
  Full Name: ${user.fullName ?? 'N/A'}
  Admin: ${user.isAdmin}
  Created: ${user.created}
''',
    );
  }
}
