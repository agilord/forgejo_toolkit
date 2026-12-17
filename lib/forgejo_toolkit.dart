/// Dart toolkit for automating Forgejo environments.
///
/// This library provides utilities to:
/// - Download and cache official Forgejo binaries
/// - Setup and manage local Forgejo instances
/// - Interact with Forgejo via a typed HTTP API client
/// - Back up and restore data directories and repositories
///
/// Example usage:
/// ```dart
/// import 'package:forgejo_toolkit/forgejo_toolkit.dart';
///
/// void main() async {
///   final manager = InstanceManager();
///
///   // Start a new instance
///   final instance = await manager.createInstance(
///     ForgejoInstanceConfig(
///       adminUsername: 'siteadmin',
///     ),
///   );
///
///   // Use the API
///   final client = instance.getClient();
///   final repo = await client.repos.createCurrentUserRepo(
///     CreateRepoOption(name: 'my-project'),
///   );
///
///   // Cleanup
///   client.dispose();
///   await instance.dispose();
/// }
/// ```
library;

// Core
export 'src/exceptions.dart';

// Binary management
export 'src/binary/binary_manager.dart';

// Instance management
export 'src/instance/app_ini.dart';
export 'src/instance/instance_config.dart';
export 'src/instance/instance_manager.dart';
export 'src/instance/database.dart';

// Backup and restore
export 'src/backup/backup_manager.dart';

// API client (the API groups and models are generated from swagger.v1.json)
export 'src/api/auth.dart';
export 'src/api/client.dart';
export 'src/api/generated/apis.dart';
export 'src/api/pagination.dart';
export 'src/api/transport.dart' show ForgejoResponseType, ForgejoUpload;
