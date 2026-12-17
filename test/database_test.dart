import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

void main() {
  group('ForgejoDatabase', () {
    test('sqlite is the default and renders the default settings', () {
      expect(ForgejoInstanceConfig().database.settings, isNull);
      final ini = AppIni.render(
        dataDir: '/d',
        port: 1,
        secretKey: 's',
        internalToken: 't',
      );
      expect(ini, contains('DB_TYPE = sqlite3'));
      expect(AppIni.readDatabaseType(ini), 'sqlite3');
    });

    test('postgres settings', () {
      const db = ForgejoDatabase.postgres(
        name: 'forgejo',
        user: 'u',
        password: 'p#ss word',
        schema: 'fg',
      );
      expect(db.settings, {
        'DB_TYPE': 'postgres',
        'HOST': '127.0.0.1:5432',
        'NAME': 'forgejo',
        'USER': 'u',
        'PASSWD': '`p#ss word`',
        'SSL_MODE': 'disable',
        'SCHEMA': 'fg',
      });
      expect(db.toString(), isNot(contains('p#ss')));
      final ini = AppIni.render(
        dataDir: '/d',
        port: 1,
        secretKey: 's',
        internalToken: 't',
        database: db.settings,
      );
      expect(ini, isNot(contains('sqlite3')));
      expect(AppIni.readDatabaseType(ini), 'postgres');
    });

    test('rejects a backtick in a value', () {
      const db = ForgejoDatabase.postgres(
        name: 'n',
        user: 'u',
        password: 'a`b',
      );
      expect(() => db.settings, throwsArgumentError);
    });

    test('parse', () {
      final db =
          ForgejoDatabase.parse(
                'postgres://me:p%40ss@db.local:6543/fg?sslmode=require',
              )
              as PostgresDatabase;
      expect(db.host, 'db.local');
      expect(db.port, 6543);
      expect(db.user, 'me');
      expect(db.password, 'p@ss');
      expect(db.name, 'fg');
      expect(db.sslMode, 'require');
      expect(
        (ForgejoDatabase.parse('postgresql://u:p@h/n') as PostgresDatabase)
            .port,
        5432,
      );
      for (final bad in [
        'mysql://u:p@h/n',
        'postgres://h/n',
        'postgres://u@h/n',
        'postgres://u:p@h',
      ]) {
        expect(() => ForgejoDatabase.parse(bad), throwsFormatException);
      }
    });
  });

  test('BackupManager.externalDatabase', () async {
    final dir = await Directory.systemTemp.createTemp('db-test-');
    addTearDown(() => dir.delete(recursive: true));
    final manager = BackupManager();
    expect(await manager.externalDatabase(dir.path), isNull);
    Future<void> write(Map<String, String>? db) async {
      await Directory('${dir.path}/conf').create();
      await File('${dir.path}/conf/app.ini').writeAsString(
        AppIni.render(
          dataDir: dir.path,
          port: 1,
          secretKey: 's',
          internalToken: 't',
          database: db,
        ),
      );
    }

    await write(null);
    expect(await manager.externalDatabase(dir.path), isNull);
    await write(
      const ForgejoDatabase.postgres(
        name: 'n',
        user: 'u',
        password: 'p',
      ).settings,
    );
    expect(await manager.externalDatabase(dir.path), 'postgres');
  });
}
