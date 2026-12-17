import 'dart:convert';
import 'dart:math';

import 'database.dart';

/// A random URL-safe password of 144 bits.
String generatePassword() {
  final random = Random.secure();
  return base64Url
      .encode(List.generate(18, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}

/// Settings of a new Forgejo instance.
class ForgejoInstanceConfig {
  /// Data directory (default: a temporary one, deleted on dispose).
  final String? dataDir;

  /// Port; `0` (the default) picks a free one, see [ForgejoInstance.port].
  final int port;

  /// Forgejo version, or `latest`.
  final String version;

  final String adminUsername;

  /// Admin password (default: random, see [generatePassword]).
  final String adminPassword;

  /// Whether [adminPassword] was generated.
  final bool adminPasswordIsGenerated;

  final String adminEmail;

  /// The database (default: SQLite in the data directory). A
  /// [PostgresDatabase] must exist and be empty, and is not part of backups.
  final ForgejoDatabase database;

  /// Additional `app.ini` settings, as `{section: {key: value}}`.
  ///
  /// For example `{'quota': {'ENABLED': 'true'}}`. These are appended to the
  /// generated configuration, so they override the defaults.
  final Map<String, Map<String, String>> extraConfig;

  ForgejoInstanceConfig({
    this.dataDir,
    this.port = 0,
    this.version = 'latest',
    this.adminUsername = 'forgejo-admin',
    String? adminPassword,
    this.adminEmail = 'admin@example.com',
    this.database = const ForgejoDatabase.sqlite(),
    this.extraConfig = const {},
  }) : adminPassword = adminPassword ?? generatePassword(),
       adminPasswordIsGenerated = adminPassword == null;
}

/// Settings for starting an existing instance.
class ForgejoStartConfig {
  final String dataDir;

  final String version;

  const ForgejoStartConfig({required this.dataDir, this.version = 'latest'});
}
