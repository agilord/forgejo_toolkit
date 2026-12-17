import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';

import '../../forgejo_toolkit.dart';
import 'forgejo_command_runner.dart';
import 'utils/exit_codes.dart';

/// Base class for all executable commands.
///
/// Output goes through the runner's [out] / [err] sinks, never `print`, so it
/// can be captured by callers and tests.
abstract class CliCommand extends Command<int> {
  ForgejoCommandRunner get _runner => runner! as ForgejoCommandRunner;

  /// Standard output sink.
  StringSink get out => _runner.out;

  /// Standard error sink.
  StringSink get err => _runner.err;

  bool get verbose => globalResults?['verbose'] == true;

  /// Whether errors should be reported as JSON.
  bool get json => false;

  /// The command itself. Errors it throws are reported by [run].
  Future<void> execute();

  @override
  Future<int> run() async {
    try {
      await execute();
      return ExitCodes.success;
    } catch (e, st) {
      return handleError(e, st);
    }
  }

  /// Completes when the process is interrupted (SIGINT or SIGTERM).
  Future<void> waitForShutdown() {
    final done = Completer<void>();
    final subscriptions = <StreamSubscription<ProcessSignal>>[];
    for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
      subscriptions.add(
        signal.watch().listen((_) {
          if (!done.isCompleted) done.complete();
        }),
      );
    }
    return done.future.whenComplete(() {
      for (final s in subscriptions) {
        s.cancel();
      }
    });
  }

  /// The integer value of the option [name], which must be given.
  int intArg(String name) =>
      optionalIntArg(name) ??
      (throw UsageException('Missing option --$name', usage));

  /// The integer value of the option [name], or `null` if it is not given.
  int? optionalIntArg(String name) {
    final value = argResults![name] as String?;
    if (value == null) return null;
    return int.tryParse(value) ??
        (throw UsageException(
          '--$name must be an integer, got "$value"',
          usage,
        ));
  }

  /// Reports [error] and returns the exit code.
  int handleError(Object error, StackTrace? stackTrace) {
    if (error is UsageException) {
      if (!json) {
        err.writeln(error.message);
        err.writeln();
        err.writeln(error.usage);
      } else {
        err.writeln(jsonEncode({'error': error.message}));
      }
      return ExitCodes.usage;
    }

    if (error is ForgejoException) {
      if (!json) {
        err.writeln('Error: ${error.message}');
        if (verbose && error.cause != null) {
          err.writeln('Cause: ${error.cause}');
        }
        if (verbose && error.stackTrace != null) {
          err.writeln(error.stackTrace);
        }
      } else {
        err.writeln(
          jsonEncode({
            'error': error.message,
            'cause': error.cause?.toString(),
          }),
        );
      }
      return ExitCodes.failure;
    }

    if (!json) {
      err.writeln('Unexpected error: $error');
      if (verbose && stackTrace != null) {
        err.writeln(stackTrace);
      }
    } else {
      err.writeln(jsonEncode({'error': error.toString()}));
    }

    return ExitCodes.failure;
  }
}

/// Base class of the commands that talk to a Forgejo server: adds the
/// connection, authentication and output options.
abstract class BaseCommand extends CliCommand {
  BaseCommand() {
    argParser.addOption(
      'url',
      help: 'Forgejo instance URL (or set FORGEJO_URL)',
    );

    argParser.addOption(
      'auth-token',
      help:
          'API token (or set FORGEJO_AUTH_TOKEN, which keeps it out of the process list)',
    );

    argParser.addOption(
      'auth-username',
      help: 'Username for authentication (or set FORGEJO_AUTH_USERNAME)',
    );

    argParser.addOption(
      'auth-password',
      help:
          'Password for authentication (prefer FORGEJO_AUTH_PASSWORD: an option is visible in the process list)',
    );

    argParser.addFlag('json', negatable: false, help: 'Output as JSON');

    argParser.addFlag(
      'quiet',
      abbr: 'q',
      negatable: false,
      help: 'Minimal output',
    );
  }

  @override
  bool get json => argResults!['json'] == true;

  bool get quiet => argResults!['quiet'] == true;

  /// Runs the command with an authenticated client, which is disposed
  /// afterwards.
  Future<void> executeWith(ForgejoClient client);

  @override
  Future<void> execute() async {
    final client = getClient();
    try {
      await executeWith(client);
    } finally {
      client.dispose();
    }
  }

  /// A client from the options or environment; a [UsageException] if the URL
  /// or credentials are missing.
  ForgejoClient getClient() {
    final url =
        argResults!['url'] as String? ?? Platform.environment['FORGEJO_URL'];

    if (url == null) {
      throw UsageException(
        'Missing required Forgejo URL. Provide --url or set FORGEJO_URL',
        usage,
      );
    }

    final auth = ForgejoAuth.fromCredentials(
      token:
          argResults!['auth-token'] as String? ??
          Platform.environment['FORGEJO_AUTH_TOKEN'],
      username:
          argResults!['auth-username'] as String? ??
          Platform.environment['FORGEJO_AUTH_USERNAME'],
      password:
          argResults!['auth-password'] as String? ??
          Platform.environment['FORGEJO_AUTH_PASSWORD'],
    );
    if (auth == null) {
      throw UsageException(
        'Authentication required. Provide --auth-token or --auth-username/--auth-password, '
        'or set FORGEJO_AUTH_TOKEN or FORGEJO_AUTH_USERNAME/FORGEJO_AUTH_PASSWORD',
        usage,
      );
    }

    return ForgejoClient(baseUrl: url, auth: auth);
  }

  /// Prints [message] unless `--quiet` or `--json`.
  void log(String message) {
    if (!quiet && !json) {
      out.writeln(message);
    }
  }

  /// Prints [message] with `--verbose`, unless `--quiet` or `--json`.
  void logVerbose(String message) {
    if (verbose && !quiet && !json) {
      out.writeln('[verbose] $message');
    }
  }

  /// Prints [data] as JSON, as IDs/names (`--quiet`) or via [humanFormatter].
  void output(dynamic data, String Function(dynamic)? humanFormatter) {
    if (json) {
      out.writeln(const JsonEncoder.withIndent('  ').convert(data));
    } else if (quiet) {
      if (data is Map) {
        final id = data['id'] ?? data['name'] ?? data['full_name'];
        if (id != null) out.writeln(id);
      } else if (data is List) {
        for (final item in data) {
          if (item is Map) {
            final id = item['id'] ?? item['name'] ?? item['full_name'];
            if (id != null) out.writeln(id);
          }
        }
      }
    } else if (humanFormatter != null) {
      out.writeln(humanFormatter(data));
    } else {
      out.writeln(data);
    }
  }

  /// Splits `owner/repo`.
  (String owner, String repo) parseRepo(String repoArg) {
    final parts = repoArg.split('/');
    if (parts.length != 2) {
      throw UsageException('Repository must be in format owner/repo', usage);
    }
    return (parts[0], parts[1]);
  }

  /// Resolves numeric IDs and label names (mixed) to label IDs.
  Future<List<int>> resolveLabelIds(
    ForgejoClient client,
    String owner,
    String repo,
    List<String> labelArgs,
  ) async {
    if (labelArgs.isEmpty) return [];

    final resolvedIds = <int>[];
    final namesToResolve = <String>[];

    for (final arg in labelArgs) {
      final id = int.tryParse(arg);
      if (id != null) {
        resolvedIds.add(id);
      } else {
        namesToResolve.add(arg);
      }
    }

    if (namesToResolve.isNotEmpty) {
      logVerbose('Resolving label names: ${namesToResolve.join(", ")}');

      final allLabels = await paginate(
        (page, limit) =>
            client.labels.repoListLabels(owner, repo, page: page, limit: limit),
      ).toList();
      final labelMap = <String, int>{
        for (final label in allLabels)
          if (label.name != null && label.id != null) label.name!: label.id!,
      };

      for (final name in namesToResolve) {
        final id = labelMap[name];
        if (id == null) {
          throw UsageException(
            'Label "$name" not found in repository $owner/$repo. '
            'Available labels: ${labelMap.keys.join(", ")}',
            usage,
          );
        }
        resolvedIds.add(id);
        logVerbose('Resolved "$name" to ID $id');
      }
    }

    return resolvedIds;
  }
}
