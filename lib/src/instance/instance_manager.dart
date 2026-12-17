import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../api/auth.dart';
import '../api/client.dart';
import '../api/generated/apis.dart';
import '../binary/binary_manager.dart';
import '../exceptions.dart';
import 'app_ini.dart';
import 'instance_config.dart';
import 'port_finder.dart';

/// A running Forgejo instance
class ForgejoInstance {
  /// The configuration the instance was created with, or `null` for an
  /// instance started from existing data (see [InstanceManager.startInstance]).
  final ForgejoInstanceConfig? config;

  /// Base URL of the instance.
  final String baseUrl;

  /// The port Forgejo listens on (chosen if the config asked for `0`).
  final int port;

  final String dataDir;

  final bool _isTempDir;

  Process? _process;

  /// The Forgejo process, or `null` once stopped.
  Process? get process => _process;

  final _ProcessLog _log;

  /// The last 30 lines Forgejo wrote to stdout and stderr.
  List<String> get recentOutput => List.unmodifiable(_log.recent);

  ForgejoInstance._({
    required this.config,
    required this.baseUrl,
    required this.port,
    required this.dataDir,
    required bool isTempDir,
    required Process process,
  }) : _isTempDir = isTempDir,
       _process = process,
       _log = _ProcessLog(process);

  /// Get an API client for this instance.
  ///
  /// Without [token] or [username] and [password], the admin credentials of
  /// the creating [config] are used. An instance started from existing data
  /// has none, so it needs explicit credentials.
  ForgejoClient getClient({
    String? username,
    String? password,
    String? token,
    http.Client? httpClient,
  }) {
    final auth =
        ForgejoAuth.fromCredentials(
          token: token,
          username: username ?? config?.adminUsername,
          password: password ?? config?.adminPassword,
        ) ??
        (throw ArgumentError(
          'This instance has no admin credentials; pass a token, or a '
          'username and a password',
        ));
    return ForgejoClient(baseUrl: baseUrl, auth: auth, httpClient: httpClient);
  }

  /// Polls `/api/healthz` until the instance is ready.
  Future<void> waitUntilReady({
    Duration timeout = const Duration(minutes: 2),
    http.Client? httpClient,
  }) async {
    final client = httpClient ?? http.Client();
    final deadline = DateTime.now().add(timeout);

    try {
      while (DateTime.now().isBefore(deadline)) {
        final exitCode = _log.exitCode;
        if (exitCode != null) {
          // A process that died while its port is held by someone else
          // most likely lost the race for it, whatever it printed.
          final message =
              'Forgejo exited with code $exitCode before becoming ready';
          if (!await PortFinder.isPortAvailable(port)) {
            throw _PortInUseException(
              '$message (port $port is in use)',
              cause: recentOutput.join('\n'),
            );
          }
          throw ForgejoException(message, cause: recentOutput.join('\n'));
        }
        if (recentOutput.any((l) => l.contains('address already in use'))) {
          throw _PortInUseException(
            'Forgejo could not bind port $port',
            cause: recentOutput.join('\n'),
          );
        }
        try {
          final response = await client
              .get(Uri.parse('$baseUrl/api/healthz'))
              .timeout(const Duration(seconds: 5));
          if (response.statusCode == 200) {
            return;
          }
        } on Exception {
          // Ignore, instance not ready yet
        }

        await Future<void>.delayed(const Duration(milliseconds: 500));
      }

      throw ForgejoException(
        'Instance did not become ready within timeout',
        cause: recentOutput.join('\n'),
      );
    } finally {
      if (httpClient == null) client.close();
    }
  }

  /// Stop the instance (SIGTERM, then SIGKILL if it does not exit in time).
  Future<void> stop({Duration timeout = const Duration(seconds: 10)}) async {
    final process = _process;
    if (process == null) return;
    _process = null;
    process.kill();
    await process.exitCode.timeout(
      timeout,
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        return process.exitCode;
      },
    );
  }

  /// Stops the instance and deletes a temporary data directory.
  Future<void> dispose() async {
    await stop();

    if (_isTempDir) {
      final dir = Directory(dataDir);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }
  }
}

/// Forgejo could not bind its port.
class _PortInUseException extends ForgejoException {
  _PortInUseException(super.message, {super.cause});
}

/// Captures the tail of a Forgejo process's output and its exit code.
class _ProcessLog {
  static const _maxLines = 30;

  final recent = Queue<String>();
  int? exitCode;

  _ProcessLog(Process process) {
    for (final stream in [process.stdout, process.stderr]) {
      stream.transform(utf8.decoder).transform(const LineSplitter()).listen((
        line,
      ) {
        recent.add(line);
        if (recent.length > _maxLines) recent.removeFirst();
      }, onError: (Object _) {});
    }
    process.exitCode.then((code) => exitCode = code);
  }
}

/// Creates and starts Forgejo instances.
class InstanceManager {
  final BinaryManager _binaryManager;

  InstanceManager({BinaryManager? binaryManager})
    : _binaryManager = binaryManager ?? BinaryManager();

  /// Creates and starts a new instance. On failure it is stopped again and a
  /// temporary data directory deleted.
  Future<ForgejoInstance> createInstance(ForgejoInstanceConfig config) async {
    ForgejoInstance? instance;
    Directory? tempDir;
    // Set once this call has started to set up a new instance, so a failure
    // can undo it (an `app.ini` left behind would make the directory look
    // like an existing instance on the next attempt).
    String? newInstanceDir;
    var dirWasEmpty = false;
    try {
      final binaryPath = await _binaryManager.getBinary(
        version: config.version,
      );

      final bool isTempDir;
      final String dataDir;
      if (config.dataDir != null) {
        dataDir = config.dataDir!;
        isTempDir = false;
      } else {
        tempDir = await Directory.systemTemp.createTemp('forgejo-');
        dataDir = tempDir.path;
        isTempDir = true;
      }

      final dir = Directory(dataDir);
      dirWasEmpty = !await dir.exists() || await dir.list().isEmpty;
      await dir.create(recursive: true);

      await Directory(p.join(dataDir, 'log')).create(recursive: true);
      await Directory(p.join(dataDir, 'repositories')).create(recursive: true);

      final configFile = File(p.join(dataDir, 'conf', 'app.ini'));
      final bool isExistingInstance = await configFile.exists();

      final int port;
      final bool shouldCreateAdmin;

      if (isExistingInstance) {
        if (config.adminPasswordIsGenerated) {
          throw ForgejoException(
            'The data directory $dataDir already holds an instance. Pass the '
            'adminPassword of its admin user, or use startInstance.',
          );
        }

        final storedPort = AppIni.readPort(await configFile.readAsString());
        port = storedPort != null
            ? await _ensureFreePort(configFile, storedPort)
            : await _port(config.port);
        shouldCreateAdmin = false;
      } else {
        port = await _port(config.port);
        shouldCreateAdmin = true;
        newInstanceDir = dataDir;

        await _writeAppIni(
          dataDir: dataDir,
          port: port,
          database: config.database.settings,
          extraConfig: config.extraConfig,
        );
      }

      instance = await _launch(
        binaryPath: binaryPath,
        dataDir: dataDir,
        configFile: configFile,
        port: port,
        portIsFlexible: isExistingInstance || config.port == 0,
        build: (process, port) => ForgejoInstance._(
          config: config,
          baseUrl: 'http://127.0.0.1:$port',
          port: port,
          dataDir: dataDir,
          isTempDir: isTempDir,
          process: process,
        ),
      );

      if (shouldCreateAdmin) {
        await _createAdminUser(
          binaryPath: binaryPath,
          dataDir: dataDir,
          instance: instance,
          username: config.adminUsername,
          password: config.adminPassword,
          email: config.adminEmail,
        );
      }

      return instance;
    } catch (e, st) {
      await instance?.stop();
      if (tempDir != null && await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      } else if (newInstanceDir != null) {
        await _undoNewInstance(newInstanceDir, wasEmpty: dirWasEmpty);
      }
      if (e is ForgejoException) rethrow;
      throw ForgejoException(
        'Failed to create instance',
        cause: e,
        stackTrace: st,
      );
    }
  }

  /// [port], or a free one if it is `0`.
  Future<int> _port(int port) async =>
      port == 0 ? await PortFinder.findAvailablePort() : port;

  /// Removes what a failed [createInstance] left in the caller's [dataDir].
  ///
  /// A directory that was empty before is emptied again; otherwise only the
  /// `app.ini` is removed, which is what marks a directory as an instance.
  Future<void> _undoNewInstance(
    String dataDir, {
    required bool wasEmpty,
  }) async {
    try {
      if (wasEmpty) {
        await for (final entity in Directory(dataDir).list()) {
          await entity.delete(recursive: true);
        }
      } else {
        final ini = File(p.join(dataDir, 'conf', 'app.ini'));
        if (await ini.exists()) await ini.delete();
      }
    } catch (_) {
      // Best effort; the original error is the one worth reporting.
    }
  }

  /// Starts the instance in an existing data directory.
  Future<ForgejoInstance> startInstance(ForgejoStartConfig config) async {
    try {
      final binaryPath = await _binaryManager.getBinary(
        version: config.version,
      );

      final dataDir = config.dataDir;

      if (!await Directory(dataDir).exists()) {
        throw ForgejoException('Data directory does not exist: $dataDir');
      }

      final configFile = File(p.join(dataDir, 'conf', 'app.ini'));
      if (!await configFile.exists()) {
        throw ForgejoException(
          'Instance not configured. Missing app.ini in $dataDir/conf',
        );
      }

      var port = AppIni.readPort(await configFile.readAsString());
      if (port == null) {
        throw ForgejoException(
          'Could not determine port from existing configuration',
        );
      }

      port = await _ensureFreePort(configFile, port);

      return await _launch(
        binaryPath: binaryPath,
        dataDir: dataDir,
        configFile: configFile,
        port: port,
        portIsFlexible: true,
        build: (process, port) => ForgejoInstance._(
          config: null,
          baseUrl: 'http://127.0.0.1:$port',
          port: port,
          dataDir: dataDir,
          isTempDir: false,
          process: process,
        ),
      );
    } catch (e, st) {
      if (e is ForgejoException) rethrow;
      throw ForgejoException(
        'Failed to start instance',
        cause: e,
        stackTrace: st,
      );
    }
  }

  /// Environment for Forgejo processes.
  ///
  /// `HOME` points into the instance directory, so Forgejo (and the `git` and
  /// `ssh` tools it runs) never reads or writes the real user's `~/.ssh`,
  /// `~/.gitconfig` or `~/.config`.
  Future<Map<String, String>> _forgejoEnvironment(String dataDir) async {
    final home = await Directory(
      p.join(dataDir, 'home'),
    ).create(recursive: true);
    return {
      'FORGEJO_WORK_DIR': dataDir,
      'FORGEJO_CUSTOM': dataDir,
      'HOME': home.path,
      'XDG_CONFIG_HOME': p.join(home.path, '.config'),
    };
  }

  /// Starts Forgejo and waits until it serves requests.
  ///
  /// Free ports are found by trying to bind them, and another process (a
  /// parallel instance, or an outgoing connection that happens to use the
  /// port) can take the port before Forgejo binds it. If Forgejo reports
  /// that and [portIsFlexible], the instance is moved to another port and
  /// started again.
  Future<ForgejoInstance> _launch({
    required String binaryPath,
    required String dataDir,
    required File configFile,
    required int port,
    required bool portIsFlexible,
    required ForgejoInstance Function(Process process, int port) build,
  }) async {
    const maxAttempts = 5;
    for (var attempt = 1; ; attempt++) {
      final process = await Process.start(binaryPath, [
        'web',
      ], environment: await _forgejoEnvironment(dataDir));
      final instance = build(process, port);
      try {
        await instance.waitUntilReady();
        return instance;
      } on _PortInUseException {
        await instance.stop();
        if (!portIsFlexible || attempt == maxAttempts) rethrow;
        final newPort = await PortFinder.findAvailablePort();
        await configFile.writeAsString(
          AppIni.withPort(
            await configFile.readAsString(),
            from: port,
            to: newPort,
          ),
        );
        port = newPort;
      } catch (_) {
        await instance.stop();
        rethrow;
      }
    }
  }

  /// Returns [port] if it is free; otherwise moves the instance to a free
  /// port, updating `app.ini`.
  ///
  /// The port stored for an existing instance may have been taken by another
  /// process since that instance was last running.
  Future<int> _ensureFreePort(File configFile, int port) async {
    if (await PortFinder.isPortAvailable(port)) return port;
    final newPort = await PortFinder.findAvailablePort();
    final content = await configFile.readAsString();
    await configFile.writeAsString(
      AppIni.withPort(content, from: port, to: newPort),
    );
    return newPort;
  }

  Future<void> _writeAppIni({
    required String dataDir,
    required int port,
    required Map<String, String>? database,
    required Map<String, Map<String, String>> extraConfig,
  }) async {
    final confDir = Directory(p.join(dataDir, 'conf'));
    await confDir.create(recursive: true);
    await File(p.join(confDir.path, 'app.ini')).writeAsString(
      AppIni.render(
        dataDir: dataDir,
        port: port,
        secretKey: _randomKey(),
        internalToken: _randomKey(),
        database: database,
        extraConfig: extraConfig,
      ),
    );
  }

  static String _randomKey() {
    final random = Random.secure();
    return base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256)));
  }

  /// Creates the admin user.
  ///
  /// The command line of `forgejo admin user create` is visible to other
  /// users of the machine (`ps`), so the user is created with a password
  /// Forgejo generates (`--random-password`, read from its output), which is
  /// then replaced by [password] through the API.
  Future<void> _createAdminUser({
    required String binaryPath,
    required String dataDir,
    required ForgejoInstance instance,
    required String username,
    required String password,
    required String email,
  }) async {
    try {
      final result = await Process.run(binaryPath, [
        'admin',
        'user',
        'create',
        '--username',
        username,
        '--random-password',
        '--email',
        email,
        '--admin',
        '--must-change-password=false',
      ], environment: await _forgejoEnvironment(dataDir));

      if (result.exitCode != 0) {
        final stderr = result.stderr.toString();
        if (stderr.contains('is reserved')) {
          throw ForgejoException(
            'Username "$username" is reserved by Forgejo; choose another one.',
          );
        }
        throw ForgejoException('Failed to create admin user: $stderr');
      }

      final bootstrapPassword = RegExp(
        r"generated random password is '([^']+)'",
      ).firstMatch(result.stdout.toString())?.group(1);
      if (bootstrapPassword == null) {
        throw ForgejoException(
          'Could not read the generated password of the admin user from the '
          'output of Forgejo',
        );
      }

      final client = instance.getClient(
        username: username,
        password: bootstrapPassword,
      );
      try {
        await client.users.editUser(
          username,
          EditUserOption(
            loginName: username,
            sourceId: 0,
            password: password,
            mustChangePassword: false,
          ),
        );
      } finally {
        client.dispose();
      }
    } catch (e, st) {
      if (e is ForgejoException) rethrow;
      throw ForgejoException(
        'Failed to create admin user',
        cause: e,
        stackTrace: st,
      );
    }
  }

  /// Releases the resources of the [BinaryManager] (not running instances).
  void dispose() {
    _binaryManager.dispose();
  }
}
