/// The database of a Forgejo instance.
sealed class ForgejoDatabase {
  const ForgejoDatabase();

  /// SQLite in the data directory (the default).
  const factory ForgejoDatabase.sqlite() = SqliteDatabase;

  /// An existing PostgreSQL database, which the toolkit neither creates nor
  /// manages.
  const factory ForgejoDatabase.postgres({
    String host,
    int port,
    required String name,
    required String user,
    required String password,
    String sslMode,
    String? schema,
  }) = PostgresDatabase;

  /// Parses `postgres://user:password@host[:port]/name[?sslmode=...&schema=...]`
  /// (or `postgresql://`).
  factory ForgejoDatabase.parse(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'postgres' && uri.scheme != 'postgresql') ||
        uri.host.isEmpty ||
        uri.userInfo.isEmpty ||
        uri.pathSegments.length != 1 ||
        uri.pathSegments.single.isEmpty) {
      throw FormatException(
        'Expected postgres://user:password@host[:port]/name',
      );
    }
    final colon = uri.userInfo.indexOf(':');
    if (colon < 0) throw FormatException('The database URL has no password');
    return PostgresDatabase(
      host: uri.host,
      port: uri.hasPort ? uri.port : 5432,
      name: uri.pathSegments.single,
      user: Uri.decodeComponent(uri.userInfo.substring(0, colon)),
      password: Uri.decodeComponent(uri.userInfo.substring(colon + 1)),
      sslMode: uri.queryParameters['sslmode'] ?? 'disable',
      schema: uri.queryParameters['schema'],
    );
  }

  /// The `[database]` section of `app.ini`, or `null` for the default
  /// (SQLite in the data directory).
  Map<String, String>? get settings;
}

/// SQLite in the data directory.
final class SqliteDatabase extends ForgejoDatabase {
  const SqliteDatabase();

  @override
  Map<String, String>? get settings => null;
}

/// An existing PostgreSQL database.
final class PostgresDatabase extends ForgejoDatabase {
  /// Host name or address.
  final String host;

  /// TCP port.
  final int port;

  /// Database name.
  final String name;

  /// User name.
  final String user;

  /// Password. It is written to `app.ini`, like the other secrets.
  final String password;

  /// `disable`, `require`, `verify-ca` or `verify-full`.
  final String sslMode;

  /// Schema to use instead of `public`.
  final String? schema;

  const PostgresDatabase({
    this.host = '127.0.0.1',
    this.port = 5432,
    required this.name,
    required this.user,
    required this.password,
    this.sslMode = 'disable',
    this.schema,
  });

  @override
  Map<String, String> get settings => {
    'DB_TYPE': 'postgres',
    'HOST': '${host.contains(':') ? '[$host]' : host}:$port',
    'NAME': _quote(name),
    'USER': _quote(user),
    'PASSWD': _quote(password),
    'SSL_MODE': sslMode,
    'SCHEMA': ?schema,
  };

  /// Quotes values that an ini parser would otherwise cut (at `#` or `;`) or
  /// trim; Forgejo reads backtick-quoted values literally.
  static String _quote(String value) {
    if (value.contains('`')) {
      throw ArgumentError.value(value, 'value', 'must not contain a backtick');
    }
    return RegExp(r'^[\w.@+-]+$').hasMatch(value) ? value : '`$value`';
  }

  @override
  String toString() => 'PostgresDatabase($user@$host:$port/$name)';
}
