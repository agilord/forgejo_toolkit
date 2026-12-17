import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

String render({Map<String, Map<String, String>> extra = const {}}) =>
    AppIni.render(
      dataDir: '/data/x',
      port: 4321,
      secretKey: 'secret',
      internalToken: 'token',
      extraConfig: extra,
    );

/// Parses the generated ini into `section -> key -> value`.
Map<String, Map<String, String>> parse(String ini) {
  final sections = <String, Map<String, String>>{'': {}};
  var current = '';
  for (final line in ini.split('\n')) {
    final t = line.trim();
    if (t.isEmpty || t.startsWith('#')) continue;
    if (t.startsWith('[')) {
      current = t.substring(1, t.length - 1);
      sections.putIfAbsent(current, () => {});
    } else {
      final i = t.indexOf('=');
      sections[current]![t.substring(0, i).trim()] = t.substring(i + 1).trim();
    }
  }
  return sections;
}

void main() {
  group('render', () {
    test('keeps all state inside the data directory', () {
      final ini = parse(render());
      expect(ini['server']!['SSH_ROOT_PATH'], '/data/x/ssh');
      expect(ini['server']!['APP_DATA_PATH'], '/data/x');
      expect(ini['database']!['PATH'], '/data/x/forgejo.db');
      expect(ini['repository']!['ROOT'], '/data/x/repositories');
      expect(ini['log']!['ROOT_PATH'], '/data/x/log');
    });

    test('listens on loopback only', () {
      expect(
        AppIni.render(
          dataDir: '/d',
          port: 1,
          secretKey: 's',
          internalToken: 't',
        ),
        contains('HTTP_ADDR = 127.0.0.1'),
      );
    });

    test('sets port, URL and secrets', () {
      final ini = parse(render());
      expect(ini['server']!['HTTP_PORT'], '4321');
      expect(ini['server']!['ROOT_URL'], 'http://127.0.0.1:4321/');
      expect(ini['security']!['SECRET_KEY'], 'secret');
      expect(ini['security']!['INTERNAL_TOKEN'], 'token');
      expect(ini['security']!['INSTALL_LOCK'], 'true');
      expect(ini['server']!['START_SSH_SERVER'], 'false');
      expect(ini['']!['RUN_MODE'], 'prod');
    });

    test('puts top-level keys before the first section', () {
      expect(render(), startsWith('APP_NAME = Forgejo\n'));
    });

    test('extra config adds sections and keys', () {
      final ini = parse(
        render(
          extra: {
            'quota': {'ENABLED': 'true'},
            'security': {'DISABLE_GIT_HOOKS': 'false'},
          },
        ),
      );
      expect(ini['quota'], {'ENABLED': 'true'});
      expect(ini['security']!['DISABLE_GIT_HOOKS'], 'false');
      expect(ini['security']!['INSTALL_LOCK'], 'true', reason: 'merged');
    });

    test('extra config overrides defaults without duplicating sections', () {
      final out = render(
        extra: {
          'service': {'DISABLE_REGISTRATION': 'true'},
        },
      );
      expect('[service]'.allMatches(out), hasLength(1));
      expect(parse(out)['service']!['DISABLE_REGISTRATION'], 'true');
    });

    test('extra config can set top-level keys', () {
      expect(
        parse(
          render(
            extra: {
              '': {'RUN_MODE': 'dev'},
            },
          ),
        )['']!['RUN_MODE'],
        'dev',
      );
    });
  });

  group('readPort / withPort', () {
    test('readPort reads HTTP_PORT', () {
      expect(AppIni.readPort(render()), 4321);
    });

    test('readPort is null without HTTP_PORT', () {
      expect(AppIni.readPort('[server]\nPROTOCOL = http\n'), isNull);
    });

    test('readPort ignores keys that merely end in HTTP_PORT', () {
      expect(AppIni.readPort('SSH_HTTP_PORT = 1\nHTTP_PORT = 2\n'), 2);
    });

    test('withPort moves HTTP_PORT and ROOT_URL only', () {
      final moved = AppIni.withPort(render(), from: 4321, to: 5555);
      final ini = parse(moved);
      expect(ini['server']!['HTTP_PORT'], '5555');
      expect(ini['server']!['ROOT_URL'], 'http://127.0.0.1:5555/');
      expect(AppIni.readPort(moved), 5555);
      expect(ini['database'], parse(render())['database']);
    });

    test('withPort leaves other ports alone', () {
      const ini = 'HTTP_PORT = 100\nSSH_PORT = 4321\n';
      expect(AppIni.withPort(ini, from: 4321, to: 5), ini);
    });
  });
}
