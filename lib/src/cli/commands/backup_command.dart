import 'package:args/command_runner.dart';

import 'backup/create_command.dart';
import 'backup/export_command.dart';
import 'backup/import_command.dart';
import 'backup/restore_command.dart';

/// Backup and restore commands
class BackupCommand extends Command<int> {
  @override
  final name = 'backup';

  @override
  final description = 'Backup and restore operations';

  BackupCommand() {
    addSubcommand(BackupCreateCommand());
    addSubcommand(BackupRestoreCommand());
    addSubcommand(BackupExportCommand());
    addSubcommand(BackupImportCommand());
  }
}
