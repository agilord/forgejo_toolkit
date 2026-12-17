@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

import 'helpers/api_helpers.dart';
import 'helpers/test_instance.dart';

/// Forgejo manages `authorized_keys` for SSH keys; these tests verify that it
/// does so inside the instance directory and never in the real home.
void main() {
  late ForgejoInstance instance;
  late ForgejoClient client;

  setUpAll(() async {
    instance = await TestInstanceHelper.createInstance();
    client = TestInstanceHelper.createClient(instance);
  });

  tearDownAll(() async {
    client.dispose();
    await instance.dispose();
  });

  test('SSH keys land in the instance, not in the real ~/.ssh', () async {
    final realHome = Platform.environment['HOME'];
    final realFile = realHome == null
        ? null
        : File('$realHome/.ssh/authorized_keys');
    final before = realFile != null && realFile.existsSync()
        ? (realFile.statSync().modified, realFile.readAsStringSync())
        : null;

    final sshKey = (await testSshKeys())[0];
    final key = await client.keys.currentPostKey(
      CreateKeyOption(title: 'isolated', key: sshKey),
    );

    final managed = File('${instance.dataDir}/ssh/authorized_keys');
    final keyBody = sshKey.split(' ')[1];
    expect(managed.readAsStringSync(), contains(keyBody));

    // Forgejo ran with a HOME inside the instance directory.
    expect(Directory('${instance.dataDir}/home').existsSync(), isTrue);

    await client.keys.currentDeleteKey(key.id!);

    if (realFile != null) {
      final after = realFile.existsSync()
          ? (realFile.statSync().modified, realFile.readAsStringSync())
          : null;
      expect(after, before, reason: 'the real authorized_keys is untouched');
    }
  });
}
