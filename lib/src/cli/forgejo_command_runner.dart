import 'dart:io' as io;

import 'package:args/command_runner.dart';

import '../version.dart';
import 'commands/backup_command.dart';
import 'commands/instance_command.dart';
import 'commands/issue_command.dart';
import 'commands/label_command.dart';
import 'commands/pr_command.dart';
import 'commands/repo_command.dart';
import 'commands/user_command.dart';

/// The `forgejo_toolkit` command line application.
class ForgejoCommandRunner extends CommandRunner<int> {
  /// Standard output sink (defaults to `stdout`).
  final StringSink out;

  /// Standard error sink (defaults to `stderr`).
  final StringSink err;

  ForgejoCommandRunner({StringSink? out, StringSink? err})
    : out = out ?? io.stdout,
      err = err ?? io.stderr,
      super(
        'forgejo_toolkit',
        'Dart toolkit for automating Forgejo environments',
      ) {
    // Global flags
    argParser.addFlag(
      'verbose',
      abbr: 'v',
      negatable: false,
      help: 'Show verbose output',
    );

    argParser.addFlag(
      'version',
      negatable: false,
      help: 'Print version information',
    );

    // Register command groups
    addCommand(InstanceCommand());
    addCommand(UserCommand());
    addCommand(RepoCommand());
    addCommand(LabelCommand());
    addCommand(IssueCommand());
    addCommand(PrCommand());
    addCommand(BackupCommand());
  }

  @override
  Future<int?> run(Iterable<String> args) async {
    final argResults = parse(args);

    // Handle --version flag
    if (argResults['version'] == true) {
      out.writeln('forgejo_toolkit version $packageVersion');
      return 0;
    }

    return await runCommand(argResults);
  }
}
