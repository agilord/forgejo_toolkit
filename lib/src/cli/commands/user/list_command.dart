import '../../../../forgejo_toolkit.dart';

import '../../base_command.dart';

class UserListCommand extends BaseCommand {
  @override
  final name = 'list';

  @override
  final description = 'List all users (admin only)';

  @override
  Future<void> executeWith(ForgejoClient client) async {
    logVerbose('Fetching user list...');

    final users = await paginate(
      (page, limit) => client.users.searchUsers(page: page, limit: limit),
    ).toList();

    output(users.map((u) => u.toJson()).toList(), (data) {
      final buffer = StringBuffer('Users:\n');
      for (final user in users) {
        buffer.writeln(
          '  ${user.id}: ${user.login} (${user.email}) ${user.isAdmin == true ? '[ADMIN]' : ''}',
        );
      }
      return buffer.toString();
    });
  }
}
