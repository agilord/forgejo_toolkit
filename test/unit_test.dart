// Tests that need no Forgejo instance.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:forgejo_toolkit/src/cli/forgejo_command_runner.dart';
import 'package:forgejo_toolkit/src/version.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('packageVersion matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('\nversion: $packageVersion\n'));
  });

  group('ForgejoAuth', () {
    test('headers', () {
      expect(
        const ForgejoAuth.userPassword('a', 'b').authorizationHeader,
        'Basic ${base64Encode(utf8.encode('a:b'))}',
      );
      expect(const ForgejoAuth.token('t').authorizationHeader, 'token t');
    });

    test(
      'fromCredentials prefers the token and needs both of user/password',
      () {
        expect(
          ForgejoAuth.fromCredentials(token: 't', username: 'a', password: 'b'),
          isA<TokenAuth>(),
        );
        expect(
          ForgejoAuth.fromCredentials(username: 'a', password: 'b'),
          isA<UserPasswordAuth>(),
        );
        expect(ForgejoAuth.fromCredentials(username: 'a'), isNull);
      },
    );

    test('toString does not leak secrets', () {
      expect(
        '${const ForgejoAuth.userPassword('a', 'secret')}',
        isNot(contains('secret')),
      );
      expect('${const ForgejoAuth.token('secret')}', isNot(contains('secret')));
    });
  });

  group('ForgejoClient', () {
    ForgejoClient client(http.Client mock) => ForgejoClient(
      baseUrl: 'http://forgejo.test',
      auth: const ForgejoAuth.token('t'),
      httpClient: mock,
    );

    test('encodes the query and sends credentials', () async {
      late http.Request seen;
      final c = client(
        MockClient((request) async {
          seen = request;
          return http.Response('{"a": 1}', 200);
        }),
      );
      final result = await c.call(
        'GET',
        '/x',
        query: {
          'page': 2,
          'skip': null,
          'labels': ['a', 'b'],
          'since': DateTime.utc(2020, 1, 2),
        },
      );
      expect(result, {'a': 1});
      expect(seen.url.path, '/api/v1/x');
      expect(seen.url.queryParametersAll['page'], ['2']);
      expect(seen.url.queryParametersAll['labels'], ['a', 'b']);
      expect(seen.url.queryParameters.containsKey('skip'), isFalse);
      expect(seen.url.queryParameters['since'], '2020-01-02T00:00:00.000Z');
      expect(seen.headers['Authorization'], 'token t');
    });

    test('maps error responses to ForgejoException', () async {
      final c = client(
        MockClient((_) async => http.Response('{"message":"nope"}', 404)),
      );
      await expectLater(
        c.call('GET', '/x'),
        throwsA(
          isA<ForgejoException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having((e) => e.message, 'message', contains('nope')),
        ),
      );
    });

    test('wraps network errors', () async {
      final c = client(
        MockClient((_) async => throw const SocketException('x')),
      );
      await expectLater(
        c.call('GET', '/x'),
        throwsA(
          isA<ForgejoException>().having(
            (e) => e.cause,
            'cause',
            isA<SocketException>(),
          ),
        ),
      );
    });

    test('a request that takes too long fails', () async {
      final c = ForgejoClient(
        baseUrl: 'http://forgejo.test',
        auth: const ForgejoAuth.token('t'),
        timeout: const Duration(milliseconds: 50),
        httpClient: MockClient((_) => Completer<http.Response>().future),
      );
      await expectLater(
        c.call('GET', '/version'),
        throwsA(
          isA<ForgejoException>().having(
            (e) => e.cause,
            'cause',
            isA<TimeoutException>(),
          ),
        ),
      );
    });

    test('dispose leaves a given HTTP client open', () async {
      var closed = false;
      final mock = _CloseTracking(() => closed = true);
      client(mock).dispose();
      expect(closed, isFalse);
      ForgejoClient(
        baseUrl: 'http://forgejo.test',
        auth: const ForgejoAuth.token('t'),
      ).dispose(); // owns its client; must not throw
    });
  });

  group('instance create', () {
    test(
      'needs a password, or --show-password to reveal a generated one',
      () async {
        final out = StringBuffer(), err = StringBuffer();
        final code = await ForgejoCommandRunner(
          out: out,
          err: err,
        ).run(['instance', 'create']);
        expect(code, isNot(0));
        expect(err.toString(), contains('--show-password'));
        expect(out.toString(), isEmpty);
      },
    );
  });

  group('ForgejoInstanceConfig', () {
    test('the admin password defaults to a random one', () {
      final a = ForgejoInstanceConfig().adminPassword;
      final b = ForgejoInstanceConfig().adminPassword;
      expect(a, isNot(b));
      expect(a.length, greaterThanOrEqualTo(24));
      expect(ForgejoInstanceConfig(adminPassword: 'x').adminPassword, 'x');
    });
  });

  group('BackupManager', () {
    late Directory tmp;
    final manager = BackupManager();

    setUp(() => tmp = Directory.systemTemp.createTempSync('backup-test-'));
    tearDown(() => tmp.deleteSync(recursive: true));

    File write(String relative, String content) =>
        File(p.join(tmp.path, relative))
          ..createSync(recursive: true)
          ..writeAsStringSync(content);

    test(
      'backup leaves out a backup directory inside the data directory',
      () async {
        write('data/a.txt', 'a');
        write('data/sub/b.txt', 'b');
        final data = p.join(tmp.path, 'data');
        final first = await manager.backup(data, p.join(data, 'backups'));
        final second = await manager.backup(data, p.join(data, 'backups'));
        expect(p.isWithin(data, second), isTrue);

        final target = p.join(tmp.path, 'restored');
        await manager.restore(second, target);
        expect(File(p.join(target, 'a.txt')).readAsStringSync(), 'a');
        expect(File(p.join(target, 'sub', 'b.txt')).readAsStringSync(), 'b');
        expect(Directory(p.join(target, 'backups')).existsSync(), isFalse);
        expect(File(first).existsSync(), isTrue);
      },
    );

    test('restoring into a non-empty directory needs overwrite', () async {
      write('data/a.txt', 'new');
      final zip = await manager.backup(
        p.join(tmp.path, 'data'),
        p.join(tmp.path, 'out'),
      );
      final target = p.join(tmp.path, 'target');
      write('target/a.txt', 'old');
      await expectLater(
        manager.restore(zip, target),
        throwsA(isA<ForgejoException>()),
      );
      expect(File(p.join(target, 'a.txt')).readAsStringSync(), 'old');
      await manager.restore(zip, target, overwrite: true);
      expect(File(p.join(target, 'a.txt')).readAsStringSync(), 'new');
    });

    test('exporting a missing repository fails', () async {
      await expectLater(
        manager.exportRepository(
          tmp.path,
          'o',
          'missing',
          p.join(tmp.path, 'out'),
        ),
        throwsA(isA<ForgejoException>()),
      );
    });

    test('a repository can be imported under another name', () async {
      write('src/repositories/o/r.git/HEAD', 'ref');
      write('src/repositories/o/r.git/objects/x', 'obj');
      final file = await manager.exportRepository(
        p.join(tmp.path, 'src'),
        'o',
        'r',
        p.join(tmp.path, 'out'),
      );
      final dst = p.join(tmp.path, 'dst');
      await manager.importRepository(file, dst, 'o2', 'r2');
      expect(
        File(p.join(dst, 'repositories/o2/r2.git/HEAD')).readAsStringSync(),
        'ref',
      );
      expect(
        File(p.join(dst, 'repositories/o2/r2.git/objects/x')).existsSync(),
        isTrue,
      );
    });
  });
}

class _CloseTracking extends http.BaseClient {
  final void Function() onClose;
  _CloseTracking(this.onClose);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      throw UnimplementedError();

  @override
  void close() => onClose();
}
