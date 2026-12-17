import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('backup and restore keep the executable bit', () async {
    final tmp = await Directory.systemTemp.createTemp('backup-modes-');
    addTearDown(() => tmp.delete(recursive: true));
    final data = Directory(p.join(tmp.path, 'data', 'hooks'))
      ..createSync(recursive: true);
    File(p.join(data.path, 'run.sh')).writeAsStringSync('#!/bin/sh\n');
    File(p.join(data.path, 'plain.txt')).writeAsStringSync('x');
    await Process.run('chmod', ['755', p.join(data.path, 'run.sh')]);

    final manager = BackupManager();
    final zip = await manager.backup(
      p.join(tmp.path, 'data'),
      p.join(tmp.path, 'out'),
    );
    final target = p.join(tmp.path, 'restored');
    await manager.restore(zip, target);

    int mode(String name) =>
        File(p.join(target, 'hooks', name)).statSync().mode & 0x1ff;
    expect(mode('run.sh') & 0x49, isNot(0));
    expect(mode('plain.txt') & 0x49, 0);
  });

  test('backup, restore and export keep empty directories', () async {
    final tmp = await Directory.systemTemp.createTemp('backup-empty-');
    addTearDown(() => tmp.delete(recursive: true));
    final repo = p.join(tmp.path, 'data', 'repositories', 'o', 'r.git');
    Directory(p.join(repo, 'refs', 'heads')).createSync(recursive: true);
    File(p.join(repo, 'HEAD')).writeAsStringSync('ref: refs/heads/main\n');

    final manager = BackupManager();
    final data = p.join(tmp.path, 'data');
    final zip = await manager.backup(data, p.join(tmp.path, 'out'));
    await manager.restore(zip, p.join(tmp.path, 'restored'));
    expect(
      Directory(
        p.join(
          tmp.path,
          'restored',
          'repositories',
          'o',
          'r.git',
          'refs',
          'heads',
        ),
      ).existsSync(),
      isTrue,
    );

    final export = await manager.exportRepository(
      data,
      'o',
      'r',
      p.join(tmp.path, 'exp'),
    );
    await manager.importRepository(export, p.join(tmp.path, 'imp'), 'o', 'c');
    expect(
      Directory(
        p.join(tmp.path, 'imp', 'repositories', 'o', 'c.git', 'refs', 'heads'),
      ).existsSync(),
      isTrue,
    );
  });
}
