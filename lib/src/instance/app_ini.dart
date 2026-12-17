/// Rendering and editing of the Forgejo `app.ini` the toolkit generates.
library;

/// Builds and edits the `app.ini` of a toolkit-managed instance.
abstract final class AppIni {
  /// The default settings of an instance, as `section -> key -> value`.
  ///
  /// Keeps all state (database, repositories, logs and the SSH
  /// `authorized_keys`) inside [dataDir]. In particular `SSH_ROOT_PATH` stops
  /// Forgejo from managing the real user's `~/.ssh/authorized_keys`.
  static Map<String, Map<String, String>> defaults({
    required String dataDir,
    required int port,
    required String secretKey,
    required String internalToken,
    Map<String, String>? database,
  }) => {
    '': {'APP_NAME': 'Forgejo', 'RUN_MODE': 'prod'},
    'server': {
      'PROTOCOL': 'http',
      'HTTP_ADDR': '127.0.0.1',
      'DOMAIN': 'localhost',
      'ROOT_URL': 'http://127.0.0.1:$port/',
      'HTTP_PORT': '$port',
      'START_SSH_SERVER': 'false',
      'SSH_ROOT_PATH': '$dataDir/ssh',
      'APP_DATA_PATH': dataDir,
    },
    'database':
        database ?? {'DB_TYPE': 'sqlite3', 'PATH': '$dataDir/forgejo.db'},
    'repository': {'ROOT': '$dataDir/repositories'},
    'security': {
      'INSTALL_LOCK': 'true',
      'SECRET_KEY': secretKey,
      'INTERNAL_TOKEN': internalToken,
    },
    'log': {'MODE': 'console', 'LEVEL': 'Info', 'ROOT_PATH': '$dataDir/log'},
    'service': {
      'DISABLE_REGISTRATION': 'false',
      'REQUIRE_SIGNIN_VIEW': 'false',
      'DEFAULT_KEEP_EMAIL_PRIVATE': 'false',
    },
    'api': {'ENABLE_BASIC_AUTHENTICATION': 'true'},
    'actions': {'ENABLED': 'true'},
  };

  /// Renders an `app.ini`.
  ///
  /// [extraConfig] is merged into the defaults: a key in an existing section
  /// replaces the default, and unknown sections are appended. The section
  /// `''` holds the top-level keys.
  static String render({
    required String dataDir,
    required int port,
    required String secretKey,
    required String internalToken,
    Map<String, String>? database,
    Map<String, Map<String, String>> extraConfig = const {},
  }) {
    final sections = {
      for (final e in defaults(
        dataDir: dataDir,
        port: port,
        secretKey: secretKey,
        internalToken: internalToken,
        database: database,
      ).entries)
        e.key: {...e.value},
    };
    extraConfig.forEach((section, values) {
      _validate(section, values);
      (sections[section] ??= {}).addAll(values);
    });

    final b = StringBuffer();
    var first = true;
    sections.forEach((section, values) {
      if (!first) b.writeln();
      first = false;
      if (section.isNotEmpty) b.writeln('[$section]');
      values.forEach((key, value) => b.writeln('$key = $value'));
    });
    return b.toString();
  }

  /// Rejects names and values that would break the file format (and so allow
  /// injecting other settings through a value).
  static void _validate(String section, Map<String, String> values) {
    final bad = RegExp(r'[\r\n\[\]]');
    final badKey = RegExp(r'[\r\n=]');
    if (bad.hasMatch(section)) {
      throw ArgumentError.value(section, 'section', 'invalid app.ini section');
    }
    values.forEach((key, value) {
      if (key.isEmpty ||
          badKey.hasMatch(key) ||
          RegExp(r'[\r\n]').hasMatch(value)) {
        throw ArgumentError.value('$key = $value', 'extraConfig', 'invalid');
      }
    });
  }

  /// The `DB_TYPE` of an `app.ini` (`sqlite3`, `postgres`, ...), or `null` if
  /// it has none.
  static String? readDatabaseType(String content) {
    var inDatabase = false;
    for (final line in content.split('\n')) {
      final t = line.trim();
      if (t.startsWith('[')) inDatabase = t == '[database]';
      final m = RegExp(r'^DB_TYPE\s*=\s*(\S+)$').firstMatch(t);
      if (inDatabase && m != null) return m.group(1);
    }
    return null;
  }

  /// The `HTTP_PORT` of an `app.ini`, or `null` if it has none.
  static int? readPort(String content) {
    final match = RegExp(
      r'^HTTP_PORT\s*=\s*(\d+)\s*$',
      multiLine: true,
    ).firstMatch(content);
    return match == null ? null : int.parse(match.group(1)!);
  }

  /// Moves an `app.ini` from port [from] to port [to] (`HTTP_PORT` and
  /// `ROOT_URL`).
  static String withPort(String content, {required int from, required int to}) {
    return content
        .replaceAll(
          RegExp('^HTTP_PORT\\s*=\\s*$from\\s*\$', multiLine: true),
          'HTTP_PORT = $to',
        )
        .replaceAll(
          'ROOT_URL = http://127.0.0.1:$from/',
          'ROOT_URL = http://127.0.0.1:$to/',
        );
  }
}
