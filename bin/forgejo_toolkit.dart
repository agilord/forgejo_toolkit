import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:forgejo_toolkit/src/cli/forgejo_command_runner.dart';
import 'package:forgejo_toolkit/src/cli/utils/exit_codes.dart';

Future<void> main(List<String> arguments) async {
  final runner = ForgejoCommandRunner();

  try {
    final exitCode = await runner.run(arguments);
    exit(exitCode ?? 0);
  } on UsageException catch (e) {
    stderr.writeln(e.message);
    stderr.writeln();
    stderr.writeln(e.usage);
    exit(ExitCodes.usage);
  } catch (e, stackTrace) {
    stderr.writeln('Unexpected error: $e');
    if (Platform.environment['VERBOSE'] == 'true') {
      stderr.writeln(stackTrace);
    }
    exit(ExitCodes.failure);
  }
}
