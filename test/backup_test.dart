@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

import 'helpers/test_instance.dart';

void main() {
  late ForgejoInstance instance;
  late ForgejoClient client;

  setUpAll(() async {
    instance = await TestInstanceHelper.createInstance();
    client = TestInstanceHelper.createClient(instance);

    // Create test repository needed by these tests
    await client.repos.createCurrentUserRepo(
      CreateRepoOption(
        name: 'test-repo',
        description: 'Test repository',
        autoInit: true,
      ),
    );
  });

  tearDownAll(() async {
    try {
      client.dispose();
      await instance.dispose();
    } catch (_) {
      // Ignore errors if setup failed
    }
  });

  group('Backup and Restore', () {
    late BackupManager backupManager;
    late String backupFile;

    setUpAll(() {
      backupManager = BackupManager();
    });

    test('create backup', () async {
      final tempBackupDir = '${instance.dataDir}/backups';
      await Directory(tempBackupDir).create(recursive: true);

      backupFile = await backupManager.backup(instance.dataDir, tempBackupDir);
      expect(await File(backupFile).exists(), isTrue);
      expect(backupFile, contains('.zip'));
    });

    test('export repository', () async {
      final tempExportDir = '${instance.dataDir}/exports';
      await Directory(tempExportDir).create(recursive: true);

      final exportFile = await backupManager.exportRepository(
        instance.dataDir,
        'forgejo-admin',
        'test-repo',
        tempExportDir,
      );
      expect(await File(exportFile).exists(), isTrue);
      expect(exportFile, contains('.zip'));
    });

    test('restore backup', () async {
      final tempRestoreDir = '${instance.dataDir}/restored';
      await backupManager.restore(backupFile, tempRestoreDir);
      expect(await Directory(tempRestoreDir).exists(), isTrue);
    });

    test('import repository', () async {
      // Export first
      final tempExportDir = '${instance.dataDir}/exports';
      await Directory(tempExportDir).create(recursive: true);

      final exportFile = await backupManager.exportRepository(
        instance.dataDir,
        'forgejo-admin',
        'test-repo',
        tempExportDir,
      );

      // Import to new location
      final tempImportDir = '${instance.dataDir}/imported';
      await backupManager.importRepository(
        exportFile,
        tempImportDir,
        'forgejo-admin',
        'imported-repo',
      );
      expect(await Directory(tempImportDir).exists(), isTrue);
    });
  });
}
