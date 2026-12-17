import 'dart:convert';
import 'dart:io';

import '../exceptions.dart';

/// Internal (not exported): runs the `git` command line tool, for tests.
class GitOperations {
  /// Extra environment for every `git` process, e.g. `HOME` to isolate the
  /// user-level git configuration.
  final Map<String, String> baseEnvironment;

  GitOperations({this.baseEnvironment = const {}});

  /// Makes git fail instead of asking for credentials on the terminal.
  static const _noPrompt = {'GIT_TERMINAL_PROMPT': '0'};

  /// Runs `git [args]` and returns its stdout.
  ///
  /// Any failure (non-zero exit, `git` not found, ...) is reported as a
  /// [ForgejoException] with [failure] as its message.
  Future<String> _git(
    String failure,
    List<String> args, {
    String? workingDirectory,
    Map<String, String>? environment,
  }) async {
    final ProcessResult result;
    try {
      result = await Process.run(
        'git',
        args,
        workingDirectory: workingDirectory,
        environment: {..._noPrompt, ...baseEnvironment, ...?environment},
      );
    } catch (e, st) {
      throw ForgejoException(failure, cause: e, stackTrace: st);
    }
    if (result.exitCode != 0) {
      throw ForgejoException(failure, cause: result.stderr.toString());
    }
    return result.stdout.toString();
  }

  /// Runs [action], reporting I/O failures as a [ForgejoException].
  Future<void> _io(String failure, Future<void> Function() action) async {
    try {
      await action();
    } catch (e, st) {
      throw ForgejoException(failure, cause: e, stackTrace: st);
    }
  }

  /// Environment that makes git send HTTP basic credentials.
  ///
  /// The credentials go through `GIT_CONFIG_*` variables, so they appear
  /// neither in the process arguments nor in the repository's `.git/config`.
  static Map<String, String> _credentials(String? username, String? password) {
    if (username == null || password == null) return const {};
    final header = base64Encode(utf8.encode('$username:$password'));
    return {
      'GIT_CONFIG_COUNT': '1',
      'GIT_CONFIG_KEY_0': 'http.extraHeader',
      'GIT_CONFIG_VALUE_0': 'Authorization: Basic $header',
    };
  }

  /// Clones [repoUrl]. The credentials are not stored in the clone: pass them
  /// again to [push] and [pull].
  Future<void> clone(
    String repoUrl,
    String localPath, {
    String? username,
    String? password,
    String? branch,
  }) async {
    await _git('Failed to clone repository', [
      'clone',
      if (branch != null) ...['--branch', branch],
      repoUrl,
      localPath,
    ], environment: _credentials(username, password));
  }

  /// Initializes a repository, creating the directory if needed.
  Future<void> init(String path) async {
    await _io(
      'Failed to initialize repository',
      () => Directory(path).create(recursive: true),
    );
    await _git('Failed to initialize repository', [
      'init',
    ], workingDirectory: path);
  }

  /// Stages [files].
  Future<void> add(String repoPath, List<String> files) => _git(
    'Failed to add files',
    ['add', ...files],
    workingDirectory: repoPath,
  );

  /// Commits the staged changes.
  ///
  /// With [author] and [email] (which must be given together) the commit is
  /// authored and committed by them; otherwise the repository's git
  /// configuration decides.
  Future<void> commit(
    String repoPath,
    String message, {
    String? author,
    String? email,
  }) async {
    if ((author == null) != (email == null)) {
      throw ArgumentError('author and email must be given together');
    }
    await _git(
      'Failed to commit',
      [
        'commit',
        '-m',
        message,
        if (author != null) ...['--author', '$author <$email>'],
      ],
      workingDirectory: repoPath,
      environment: {
        'GIT_COMMITTER_NAME': ?author,
        'GIT_COMMITTER_EMAIL': ?email,
      },
    );
  }

  Future<void> push(
    String repoPath, {
    String? remote,
    String? branch,
    bool setUpstream = false,
    String? username,
    String? password,
  }) => _git(
    'Failed to push',
    ['push', if (setUpstream) '--set-upstream', remote ?? 'origin', ?branch],
    workingDirectory: repoPath,
    environment: _credentials(username, password),
  );

  Future<void> pull(
    String repoPath, {
    String? remote,
    String? branch,
    String? username,
    String? password,
  }) => _git(
    'Failed to pull',
    ['pull', ?remote, ?branch],
    workingDirectory: repoPath,
    environment: _credentials(username, password),
  );

  /// Creates a branch, and checks it out if [checkout].
  Future<void> createBranch(
    String repoPath,
    String branchName, {
    bool checkout = true,
  }) => _git('Failed to create branch', [
    if (checkout) ...['checkout', '-b'] else 'branch',
    branchName,
  ], workingDirectory: repoPath);

  Future<void> checkout(String repoPath, String branchName) => _git(
    'Failed to checkout branch',
    ['checkout', branchName],
    workingDirectory: repoPath,
  );

  /// Adds the remote [name], or updates its URL.
  Future<void> setRemote(String repoPath, String name, String url) async {
    final remotes = await _git('Failed to set remote', [
      'remote',
    ], workingDirectory: repoPath);
    await _git('Failed to set remote', [
      'remote',
      remotes.split('\n').contains(name) ? 'set-url' : 'add',
      name,
      url,
    ], workingDirectory: repoPath);
  }

  /// The current branch name.
  Future<String> getCurrentBranch(String repoPath) async => (await _git(
    'Failed to get current branch',
    ['branch', '--show-current'],
    workingDirectory: repoPath,
  )).trim();

  /// The short `git status`.
  Future<String> status(String repoPath) => _git('Failed to get status', [
    'status',
    '--short',
  ], workingDirectory: repoPath);
}
