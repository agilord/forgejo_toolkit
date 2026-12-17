/// Helpers for API coverage tests.
library;

import 'dart:convert';
import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

/// Calls [f] and returns its result, or `null` if the server answered with an
/// error. Use for operations whose outcome depends on server configuration
/// (disabled features, missing runners, ...); the call is still exercised and
/// recorded by the coverage tooling.
Future<T?> attempt<T>(Future<T> Function() f) async {
  try {
    return await f();
  } on ForgejoException catch (e) {
    printOnFailure('attempt failed: $e');
    return null;
  }
}

/// Expects [f] to fail with an API error having one of [statuses].
Future<void> expectApiError(
  Future<Object?> f, [
  Set<int> statuses = const {404},
]) async {
  try {
    await f;
  } on ForgejoException catch (e) {
    expect(statuses, contains(e.statusCode), reason: '$e');
    return;
  }
  fail('Expected an API error with status in $statuses');
}

/// A small upload for attachment tests.
ForgejoUpload textUpload(String name, [String content = 'hello']) =>
    ForgejoUpload(content.codeUnits, filename: name);

/// Base64 of a 1x1 PNG, for avatar uploads.
const tinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

/// Runs [executable] with [args]; fails the test if it exits non-zero.
Future<String> _run(
  String executable,
  List<String> args, {
  Map<String, String>? environment,
}) async {
  final r = await Process.run(executable, args, environment: environment);
  if (r.exitCode != 0) fail('$executable ${args.join(' ')}: ${r.stderr}');
  return r.stdout as String;
}

/// Public keys of three freshly generated, throw-away ed25519 SSH key pairs
/// (made with `ssh-keygen`; the private halves are discarded).
Future<List<String>> testSshKeys() => _sshKeys ??= _generateSshKeys();
Future<List<String>>? _sshKeys;

Future<List<String>> _generateSshKeys() async {
  final dir = await Directory.systemTemp.createTemp('ssh-keys-');
  try {
    return [
      for (final n in ['a', 'b', 'c'])
        await () async {
          final path = '${dir.path}/test_$n';
          await _run('ssh-keygen', [
            '-q', '-t', 'ed25519', '-N', '', '-C', 'test_$n', '-f', path, //
          ]);
          return (await File('$path.pub').readAsString()).trim();
        }(),
    ];
  } finally {
    await dir.delete(recursive: true);
  }
}

/// A throw-away OpenPGP key for admin@example.com, made with `gpg`.
class TestGpgKey {
  /// The armored public key.
  final String publicKey;

  final String _armoredSecretKey;

  TestGpgKey._(this.publicKey, this._armoredSecretKey);

  /// Signs [text] (detached, armored) with the key, using a throw-away
  /// `GNUPGHOME`.
  Future<String> sign(String text) => _withHome((home, gpg) async {
    final secret = File('${home.path}/secret.asc')
      ..writeAsStringSync(_armoredSecretKey);
    await gpg(['--import', secret.path]);
    return gpg([
      '--armor',
      '--detach-sign',
      '--local-user',
      'admin@example.com',
    ], stdin: text);
  });
}

/// The test GPG key, generated once per test process. `null` if `gpg` is not
/// installed.
Future<TestGpgKey?> testGpgKey() => _gpgKey ??= _generateGpgKey();
Future<TestGpgKey?>? _gpgKey;

Future<TestGpgKey?> _generateGpgKey() async {
  try {
    return await _withHome((home, gpg) async {
      await gpg([
        '--passphrase',
        '',
        '--quick-generate-key',
        'Test Admin <admin@example.com>',
        'ed25519',
        'sign',
        'never',
      ]);
      return TestGpgKey._(
        await gpg(['--armor', '--export', 'admin@example.com']),
        await gpg(['--armor', '--export-secret-keys', 'admin@example.com']),
      );
    });
  } on ProcessException {
    return null;
  }
}

/// Runs [body] with a temporary `GNUPGHOME` and a `gpg` runner for it; the
/// home (and its agent) is cleaned up afterwards.
Future<T> _withHome<T>(
  Future<T> Function(
    Directory home,
    Future<String> Function(List<String> args, {String? stdin}) gpg,
  )
  body,
) async {
  final home = await Directory.systemTemp.createTemp('gpg-');
  final env = {'GNUPGHOME': home.path};
  Future<String> gpg(List<String> args, {String? stdin}) async {
    final p = await Process.start('gpg', [
      '--batch',
      '--pinentry-mode',
      'loopback',
      ...args,
    ], environment: env);
    if (stdin != null) p.stdin.write(stdin);
    await p.stdin.close();
    final out = p.stdout.transform(utf8.decoder).join();
    final err = p.stderr.transform(utf8.decoder).join();
    if (await p.exitCode != 0) fail('gpg ${args.join(' ')}: ${await err}');
    return out;
  }

  try {
    return await body(home, gpg);
  } finally {
    try {
      await Process.run('gpgconf', ['--kill', 'all'], environment: env);
    } on ProcessException {
      // No gpgconf, no agent to stop.
    }
    await home.delete(recursive: true);
  }
}

/// Polls [f] until it returns a non-empty list (for asynchronous server work).
Future<List<T>> eventually<T>(
  Future<List<T>> Function() f, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (true) {
    final result = await f();
    if (result.isNotEmpty || DateTime.now().isAfter(deadline)) return result;
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
}
