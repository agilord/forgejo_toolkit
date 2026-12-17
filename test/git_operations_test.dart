import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:forgejo_toolkit/src/git/git_operations.dart';
import 'package:test/test.dart';

/// `GitOperations` against local repositories only (no Forgejo needed). Git
/// runs with a temporary `HOME`, so the real `~/.gitconfig` and `~/.ssh` are
/// never read.
void main() {
  late Directory tmp;
  late GitOperations git;
  late String repo;
  late String remote;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('git-ops-');
    final home = await Directory('${tmp.path}/home').create();
    git = GitOperations(
      baseEnvironment: {
        'HOME': home.path,
        'XDG_CONFIG_HOME': home.path,
        'GIT_CONFIG_NOSYSTEM': '1',
      },
    );
    repo = '${tmp.path}/work';
    remote = '${tmp.path}/remote.git';
    final init = await Process.run(
      'git',
      ['init', '--bare', '--initial-branch=main', remote],
      environment: {'HOME': home.path, 'GIT_CONFIG_NOSYSTEM': '1'},
    );
    expect(init.exitCode, 0, reason: '${init.stderr}');
  });

  tearDownAll(() => tmp.delete(recursive: true));

  void writeFile(String repoPath, String name, String content) {
    File('$repoPath/$name')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  Future<void> commitFile(String name, String content, String message) async {
    writeFile(repo, name, content);
    await git.add(repo, [name]);
    await git.commit(repo, message, author: 'Tester', email: 't@example.com');
  }

  test('init, add and commit', () async {
    await git.init(repo);
    expect(Directory('$repo/.git').existsSync(), isTrue);
    expect(await git.status(repo), isEmpty);

    writeFile(repo, 'dir/a.txt', 'one');
    expect(File('$repo/dir/a.txt').readAsStringSync(), 'one');
    expect(await git.status(repo), contains('dir/'));

    await git.add(repo, ['dir/a.txt']);
    await git.commit(repo, 'first', author: 'Tester', email: 't@example.com');
    expect(await git.status(repo), isEmpty);

    writeFile(repo, 'dir/a.txt', 'two');
    expect(File('$repo/dir/a.txt').readAsStringSync(), 'two');
    expect(await git.status(repo), contains('M dir/a.txt'));
  });

  test('branches', () async {
    await git.add(repo, ['dir/a.txt']);
    await git.commit(repo, 'second', author: 'Tester', email: 't@example.com');
    await git.checkout(repo, 'HEAD'); // no-op, still works
    await git.createBranch(repo, 'feature');
    expect(await git.getCurrentBranch(repo), 'feature');
    final main =
        (await Process.run(
              'git',
              ['branch', '--format=%(refname:short)'],
              workingDirectory: repo,
              environment: git.baseEnvironment,
            )).stdout
            .toString()
            .split('\n')
            .firstWhere((b) => b.isNotEmpty && b != 'feature');
    await git.checkout(repo, main);
    expect(await git.getCurrentBranch(repo), main);
    await git.createBranch(repo, 'other', checkout: false);
    expect(await git.getCurrentBranch(repo), main);
  });

  test('remote: set (add, then update), push and pull', () async {
    await git.setRemote(repo, 'origin', '/nonexistent');
    await git.setRemote(repo, 'origin', remote); // exists: updates the URL
    final branch = await git.getCurrentBranch(repo);
    // Make the bare remote's HEAD point at the pushed branch, so clones check
    // it out whatever git's default branch name is.
    await Process.run(
      'git',
      ['symbolic-ref', 'HEAD', 'refs/heads/$branch'],
      workingDirectory: remote,
      environment: git.baseEnvironment,
    );
    await git.push(repo, branch: branch, setUpstream: true);

    final clone = '${tmp.path}/clone';
    await git.clone(remote, clone);
    expect(File('$clone/dir/a.txt').readAsStringSync(), 'two');

    await commitFile('b.txt', 'b', 'third');
    await git.push(repo, branch: branch);
    await git.pull(clone);
    expect(File('$clone/b.txt').existsSync(), isTrue);
  });

  test('clone a given branch', () async {
    final clone = '${tmp.path}/clone-feature';
    await git.push(repo, remote: 'origin', branch: 'other');
    await git.clone(remote, clone, branch: 'other');
    expect(await git.getCurrentBranch(clone), 'other');
  });

  group('failures are ForgejoExceptions with git output', () {
    test('not a repository', () async {
      final empty = await Directory('${tmp.path}/empty').create();
      await expectLater(
        git.status(empty.path),
        throwsA(
          isA<ForgejoException>()
              .having((e) => e.message, 'message', 'Failed to get status')
              .having((e) => '${e.cause}', 'cause', contains('not a git')),
        ),
      );
    });

    test('unknown branch', () async {
      await expectLater(
        git.checkout(repo, 'no-such-branch'),
        throwsA(isA<ForgejoException>()),
      );
    });

    test('clone of a missing repository', () async {
      await expectLater(
        git.clone('${tmp.path}/missing.git', '${tmp.path}/x'),
        throwsA(isA<ForgejoException>()),
      );
    });

    test('commit with nothing staged', () async {
      await expectLater(
        git.commit(repo, 'empty', author: 'Tester', email: 't@example.com'),
        throwsA(isA<ForgejoException>()),
      );
    });
  });
}
