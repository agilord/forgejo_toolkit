import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import '../exceptions.dart';
import '../instance/app_ini.dart';

/// Backs up and restores the data directory of a Forgejo instance, and
/// exports and imports single repositories.
///
/// Backups are plain copies of the files. Stop the instance first (or accept
/// that a running instance may leave the SQLite database in an inconsistent
/// state in the archive).
///
/// A database outside the data directory (PostgreSQL) is **not** part of the
/// backup: see [externalDatabase] and dump it separately (`pg_dump`).
class BackupManager {
  /// The `DB_TYPE` (e.g. `postgres`) of the instance in [dataDir] if its
  /// database is not SQLite in the data directory, so [backup] does not
  /// include it; otherwise `null`.
  Future<String?> externalDatabase(String dataDir) async {
    final ini = File(p.join(dataDir, 'conf', 'app.ini'));
    if (!await ini.exists()) return null;
    final type = AppIni.readDatabaseType(await ini.readAsString());
    return type == null || type == 'sqlite3' ? null : type;
  }

  /// Zips [dataDir] into a new file in [backupPath] (created if missing) and
  /// returns the path of that file.
  ///
  /// [backupPath] may be inside [dataDir]; it is then left out of the archive.
  Future<String> backup(String dataDir, String backupPath) async {
    try {
      await Directory(backupPath).create(recursive: true);
      final file = p.join(backupPath, 'forgejo-backup-${_timestamp()}.zip');
      await _zip(Directory(dataDir), file, exclude: backupPath);
      return file;
    } catch (e, st) {
      throw _failure('Failed to create backup', e, st);
    }
  }

  /// Extracts the backup [backupFile] into [targetDir].
  ///
  /// Fails if [targetDir] is not empty, unless [overwrite] is set: existing
  /// files are then replaced.
  Future<void> restore(
    String backupFile,
    String targetDir, {
    bool overwrite = false,
  }) async {
    try {
      await _unzip(backupFile, targetDir, overwrite: overwrite);
    } catch (e, st) {
      throw _failure('Failed to restore backup', e, st);
    }
  }

  /// Zips the repository `owner/repo` of [dataDir] into a new file in
  /// [exportPath] (created if missing) and returns the path of that file.
  Future<String> exportRepository(
    String dataDir,
    String owner,
    String repo,
    String exportPath,
  ) async {
    try {
      final repoDir = Directory(
        p.join(dataDir, 'repositories', owner, '$repo.git'),
      );
      if (!await repoDir.exists()) {
        throw ForgejoException('Repository $owner/$repo not found');
      }
      await Directory(exportPath).create(recursive: true);
      final file = p.join(exportPath, '$owner-$repo-${_timestamp()}.zip');
      await _zip(repoDir, file, prefix: '$repo.git');
      return file;
    } catch (e, st) {
      throw _failure('Failed to export repository', e, st);
    }
  }

  /// Imports an archive made by [exportRepository] as the repository
  /// `owner/repo` of [dataDir].
  ///
  /// The repository name need not match the exported one. Fails if the
  /// repository already exists, unless [overwrite] is set.
  Future<void> importRepository(
    String importFile,
    String dataDir,
    String owner,
    String repo, {
    bool overwrite = false,
  }) async {
    try {
      await _unzip(
        importFile,
        p.join(dataDir, 'repositories', owner, '$repo.git'),
        stripFirstSegment: true,
        overwrite: overwrite,
      );
    } catch (e, st) {
      throw _failure('Failed to import repository', e, st);
    }
  }

  /// A sortable UTC timestamp with millisecond precision, e.g.
  /// `20261217T101500123Z`, for file names.
  static String _timestamp() =>
      DateTime.now().toUtc().toIso8601String().replaceAll(RegExp(r'[-:.]'), '');

  static ForgejoException _failure(String message, Object e, StackTrace st) =>
      e is ForgejoException
      ? e
      : ForgejoException(message, cause: e, stackTrace: st);

  /// Zips the files below [dir] into [zipPath], leaving out those below
  /// [exclude]. Empty directories are kept. Entry names are relative to [dir], below [prefix] if given.
  static Future<void> _zip(
    Directory dir,
    String zipPath, {
    String? exclude,
    String? prefix,
  }) async {
    final encoder = ZipFileEncoder()..create(zipPath);
    try {
      final root = p.absolute(dir.path);
      final excluded = exclude == null ? null : p.absolute(exclude);
      await for (final entity in dir.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File && entity is! Directory) continue;
        final path = p.absolute(entity.path);
        if (excluded != null &&
            (p.equals(excluded, path) || p.isWithin(excluded, path))) {
          continue;
        }
        final name = p.relative(path, from: root);
        final entryName = prefix == null ? name : p.join(prefix, name);
        if (entity is File) {
          await encoder.addFile(entity, entryName);
        } else if (await (entity as Directory).list().isEmpty) {
          // Empty directories matter, e.g. `refs/heads` of a bare repository.
          encoder.addArchiveFile(ArchiveFile.directory('$entryName/'));
        }
      }
    } finally {
      await encoder.close();
    }
  }

  /// Restores the executable bit (repository hooks need it).
  static Future<void> _restoreExecutable(String path, int permissions) async {
    if (permissions & 0x49 == 0) return;
    final result = await Process.run('chmod', [
      permissions.toRadixString(8),
      path,
    ]);
    if (result.exitCode != 0) {
      throw ForgejoException(
        'Failed to restore the permissions of $path',
        cause: result.stderr.toString(),
      );
    }
  }

  /// Extracts [zipPath] into [target], refusing entries that would end up
  /// outside of it, and a non-empty [target] unless [overwrite] is set.
  static Future<void> _unzip(
    String zipPath,
    String target, {
    bool stripFirstSegment = false,
    required bool overwrite,
  }) async {
    target = p.normalize(p.absolute(target));
    final dir = Directory(target);
    if (!overwrite && await dir.exists() && !await dir.list().isEmpty) {
      throw ForgejoException(
        '$target is not empty; use overwrite to replace its files',
      );
    }
    final input = InputFileStream(zipPath);
    try {
      final archive = ZipDecoder().decodeStream(input);
      for (final entry in archive) {
        var name = entry.name;
        if (stripFirstSegment) {
          final parts = p.posix.split(name);
          if (parts.length < 2) continue;
          name = p.posix.joinAll(parts.skip(1));
        }
        final path = p.normalize(p.join(target, name));
        if (!p.isWithin(target, path)) {
          throw ForgejoException('Unsafe path in archive: ${entry.name}');
        }
        if (entry.isFile) {
          final file = File(path);
          await file.parent.create(recursive: true);
          final output = OutputFileStream(path);
          try {
            entry.writeContent(output);
          } finally {
            await output.close();
          }
          await _restoreExecutable(path, entry.unixPermissions);
        } else if (entry.isDirectory) {
          await Directory(path).create(recursive: true);
        }
      }
    } finally {
      await input.close();
    }
  }
}
