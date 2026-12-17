/// Test instance helper for integration tests
library;

import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:forgejo_toolkit/src/git/git_operations.dart';

import 'recording_client.dart';

/// Helper to create and manage test Forgejo instances.
///
/// All instances started through [InstanceManager] run with `HOME` inside
/// their own data directory (`<dataDir>/home`), so tests never touch the real
/// `~/.ssh`, `~/.gitconfig` or `~/.config`. Tests must start instances through
/// this helper and run `git` through [gitOperations] / [gitEnvironment].
class TestInstanceHelper {
  /// A manager for tests that exercise create/stop/start themselves.
  static InstanceManager createManager() => InstanceManager();

  /// Environment that isolates `git` (and `ssh`) from the real user home.
  static Map<String, String> gitEnvironment(ForgejoInstance instance) {
    final home = Directory('${instance.dataDir}/home')
      ..createSync(recursive: true);
    return {
      'HOME': home.path,
      'XDG_CONFIG_HOME': '${home.path}/.config',
      'GIT_CONFIG_NOSYSTEM': '1',
    };
  }

  /// [GitOperations] running with [gitEnvironment].
  static GitOperations gitOperations(ForgejoInstance instance) =>
      GitOperations(baseEnvironment: gitEnvironment(instance));

  /// Create a new temporary Forgejo instance for testing
  static Future<ForgejoInstance> createInstance({
    Map<String, Map<String, String>> extraConfig = const {},
  }) async {
    final manager = createManager();

    final instance = await manager.createInstance(
      ForgejoInstanceConfig(
        version: 'latest',
        adminUsername: 'forgejo-admin',
        adminPassword: 'admin123',
        adminEmail: 'admin@example.com',
        extraConfig: extraConfig,
      ),
    );

    await instance.waitUntilReady(timeout: const Duration(minutes: 5));

    return instance;
  }

  /// A recording HTTP client for additional clients created in tests.
  static RecordingHttpClient recordingClient() => RecordingHttpClient();

  /// Create a client for the given instance
  static ForgejoClient createClient(ForgejoInstance instance) {
    return instance.getClient(
      username: 'forgejo-admin',
      password: 'admin123',
      httpClient: RecordingHttpClient(),
    );
  }
}
