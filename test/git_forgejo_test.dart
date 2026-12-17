@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:forgejo_toolkit/src/git/git_operations.dart';
import 'package:test/test.dart';

import 'helpers/test_instance.dart';

/// `GitOperations` against a real Forgejo instance (clone and push over HTTP).
void main() {
  late ForgejoInstance instance;
  late ForgejoClient client;
  late GitOperations git;

  setUpAll(() async {
    instance = await TestInstanceHelper.createInstance();
    client = TestInstanceHelper.createClient(instance);
    git = TestInstanceHelper.gitOperations(instance);
    await client.repos.createCurrentUserRepo(
      const CreateRepoOption(name: 'test-repo', autoInit: true),
    );
  });

  tearDownAll(() async {
    client.dispose();
    await instance.dispose();
  });

  test('clone, commit and push, then see the commit through the API', () async {
    final path = '${instance.dataDir}/git-cloned-repo';
    await git.clone(
      '${instance.baseUrl}/forgejo-admin/test-repo.git',
      path,
      username: 'forgejo-admin',
      password: 'admin123',
    );
    expect(Directory('$path/.git').existsSync(), isTrue);

    File('$path/pushed.txt').writeAsStringSync('from git');
    await git.add(path, ['pushed.txt']);
    await git.commit(
      path,
      'Pushed by GitOperations',
      author: 'Tester',
      email: 't@example.com',
    );
    await git.push(path, username: 'forgejo-admin', password: 'admin123');

    final file = await client.contents.getContents(
      'forgejo-admin',
      'test-repo',
      'pushed.txt',
    );
    expect(file.name, 'pushed.txt');
  });
}
