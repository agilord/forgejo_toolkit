@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:forgejo_toolkit/src/cli/forgejo_command_runner.dart';
import 'package:test/test.dart';

import 'helpers/test_instance.dart';

void main() {
  late ForgejoInstance instance;
  late ForgejoClient client;
  const owner = 'forgejo-admin';

  var stdout = StringBuffer();
  var stderr = StringBuffer();

  /// Runs a CLI command in-process with the test instance's credentials,
  /// capturing its output in [stdout] / [stderr]. Returns the exit code.
  Future<int> cli(List<String> args, {bool quiet = true}) async {
    stdout = StringBuffer();
    stderr = StringBuffer();
    final runner = ForgejoCommandRunner(out: stdout, err: stderr);
    final code = await runner.run([
      ...args,
      '--url',
      instance.baseUrl,
      '--auth-username',
      owner,
      '--auth-password',
      'admin123',
      if (quiet) '--quiet',
    ]);
    return code ?? 0;
  }

  setUpAll(() async {
    instance = await TestInstanceHelper.createInstance();
    client = TestInstanceHelper.createClient(instance);
  });

  tearDownAll(() async {
    try {
      client.dispose();
      await instance.dispose();
    } catch (_) {}
  });

  group('users', () {
    test('create, get, list, update, delete', () async {
      expect(
        await cli([
          'user',
          'create',
          '--username',
          'cliuser',
          '--email',
          'cli@example.com',
          '--password',
          'password123',
        ]),
        0,
      );
      expect((await client.users.get('cliuser')).login, 'cliuser');
      expect(await cli(['user', 'get', '--username', 'cliuser']), 0);
      expect(await cli(['user', 'list']), 0);
      expect(
        await cli([
          'user',
          'update',
          '--username',
          'cliuser',
          '--full-name',
          'CLI User',
        ]),
        0,
      );
      expect((await client.users.get('cliuser')).fullName, 'CLI User');
      expect(await cli(['user', 'delete', '--username', 'cliuser']), 0);
    });
  });

  group('repositories, labels and issues', () {
    const repo = '$owner/clirepo';

    test('repository commands', () async {
      expect(
        await cli(['repo', 'create', '--name', 'clirepo', '--auto-init']),
        0,
      );
      expect(await cli(['repo', 'get', '--repo', repo]), 0);
      expect(await cli(['repo', 'list']), 0);
    });

    test('label commands', () async {
      expect(
        await cli([
          'label',
          'create',
          '--repo',
          repo,
          '--name',
          'bug',
          '--color',
          'ff0000',
        ]),
        0,
      );
      final labels = await client.labels.repoListLabels(owner, 'clirepo');
      expect(labels.single.name, 'bug');
      final id = '${labels.single.id}';
      expect(await cli(['label', 'list', '--repo', repo]), 0);
      expect(await cli(['label', 'get', '--repo', repo, '--id', id]), 0);
      expect(
        await cli([
          'label',
          'update',
          '--repo',
          repo,
          '--id',
          id,
          '--name',
          'defect',
        ]),
        0,
      );
      expect(
        (await client.labels.repoGetLabel(
          owner,
          'clirepo',
          labels.single.id!,
        )).name,
        'defect',
      );
      expect(await cli(['label', 'delete', '--repo', repo, '--id', id]), 0);
      expect(
        await cli([
          'label',
          'create',
          '--repo',
          repo,
          '--name',
          'bug',
          '--color',
          'ff0000',
        ]),
        0,
      );
    });

    test('issue commands', () async {
      expect(
        await cli([
          'issue',
          'create',
          '--repo',
          repo,
          '--title',
          'CLI issue',
          '--body',
          'from the CLI',
          '--labels',
          'bug',
        ]),
        0,
      );
      final created = await client.issues.getIssue(owner, 'clirepo', 1);
      expect(created.title, 'CLI issue');
      expect(created.labels!.map((l) => l.name), ['bug']);

      expect(await cli(['issue', 'list', '--repo', repo]), 0);
      expect(await cli(['issue', 'get', '--repo', repo, '--number', '1']), 0);
      expect(
        await cli([
          'issue',
          'comment',
          '--repo',
          repo,
          '--number',
          '1',
          '--body',
          'a comment',
        ]),
        0,
      );
      expect(
        await client.comments.getComments(owner, 'clirepo', 1),
        hasLength(1),
      );

      expect(
        await cli(['issue', 'clear-labels', '--repo', repo, '--number', '1']),
        0,
      );
      expect(await client.labels.getLabels(owner, 'clirepo', 1), isEmpty);
      expect(
        await cli([
          'issue',
          'add-label',
          '--repo',
          repo,
          '--number',
          '1',
          '--labels',
          'bug',
        ]),
        0,
      );
      expect(await client.labels.getLabels(owner, 'clirepo', 1), hasLength(1));
      expect(
        await cli([
          'issue',
          'remove-label',
          '--repo',
          repo,
          '--number',
          '1',
          '--label',
          'bug',
        ]),
        0,
      );
      expect(await client.labels.getLabels(owner, 'clirepo', 1), isEmpty);

      expect(await cli(['issue', 'close', '--repo', repo, '--number', '1']), 0);
      expect(
        (await client.issues.getIssue(owner, 'clirepo', 1)).state,
        'closed',
      );
    });

    test('pull request commands', () async {
      final base = (await client.branches.listBranches(
        owner,
        'clirepo',
      )).first.name!;
      await client.branches.createBranch(
        owner,
        'clirepo',
        CreateBranchRepoOption(newBranchName: 'topic', oldBranchName: base),
      );
      await client.contents.createFile(
        owner,
        'clirepo',
        'topic.txt',
        CreateFileOptions(
          content: base64Encode(utf8.encode('topic')),
          message: 'topic',
          branch: 'topic',
        ),
      );
      expect(
        await cli([
          'pr',
          'create',
          '--repo',
          repo,
          '--title',
          'CLI PR',
          '--head',
          'topic',
          '--base',
          base,
        ]),
        0,
      );
      final pr = (await client.pulls.listPullRequests(owner, 'clirepo')).single;
      final n = '${pr.number}';
      expect(await cli(['pr', 'list', '--repo', repo]), 0);
      expect(
        await cli([
          'pr',
          'add-label',
          '--repo',
          repo,
          '--number',
          n,
          '--labels',
          'bug',
        ]),
        0,
      );
      expect(
        await client.labels.getLabels(owner, 'clirepo', pr.number!),
        hasLength(1),
      );
      expect(
        await cli([
          'pr',
          'remove-label',
          '--repo',
          repo,
          '--number',
          n,
          '--label',
          'bug',
        ]),
        0,
      );
      expect(
        await cli(['pr', 'clear-labels', '--repo', repo, '--number', n]),
        0,
      );
      expect(await cli(['pr', 'merge', '--repo', repo, '--number', n]), 0);
      expect(
        (await client.pulls.getPullRequest(
          owner,
          'clirepo',
          pr.number!,
        )).merged,
        isTrue,
      );
    });

    test('closing a pull request', () async {
      final base = (await client.branches.listBranches(
        owner,
        'clirepo',
      )).first.name!;
      await client.branches.createBranch(
        owner,
        'clirepo',
        CreateBranchRepoOption(newBranchName: 'other', oldBranchName: base),
      );
      await client.contents.createFile(
        owner,
        'clirepo',
        'other.txt',
        CreateFileOptions(
          content: base64Encode(utf8.encode('other')),
          message: 'other',
          branch: 'other',
        ),
      );
      final pr = await client.pulls.createPullRequest(
        owner,
        'clirepo',
        CreatePullRequestOption(title: 'To close', head: 'other', base: base),
      );
      expect(
        await cli(['pr', 'close', '--repo', repo, '--number', '${pr.number}']),
        0,
      );
      expect(
        (await client.pulls.getPullRequest(owner, 'clirepo', pr.number!)).state,
        'closed',
      );
    });

    test('repository deletion', () async {
      expect(await cli(['repo', 'delete', '--repo', repo]), 0);
      expect(await client.repos.currentListRepos(), isEmpty);
    });
  });

  group('output', () {
    test('human readable output goes to the injected sink', () async {
      expect(await cli(['repo', 'list'], quiet: false), 0);
      expect(stderr.toString(), isEmpty);
    });

    test('--json prints parseable JSON', () async {
      expect(
        await cli(['user', 'get', '--username', owner, '--json'], quiet: false),
        0,
      );
      final data = jsonDecode(stdout.toString()) as Map<String, dynamic>;
      expect(data['login'], owner);
    });

    test('API errors exit non-zero with the server message', () async {
      expect(
        await cli(['repo', 'get', '--repo', '$owner/missing'], quiet: false),
        isNot(0),
      );
      expect(stderr.toString(), contains('Error'));
    });

    test('--version prints the version', () async {
      final out = StringBuffer();
      final code = await ForgejoCommandRunner(out: out).run(['--version']);
      expect(code, 0);
      expect(out.toString(), contains('forgejo_toolkit version'));
    });
  });
}
