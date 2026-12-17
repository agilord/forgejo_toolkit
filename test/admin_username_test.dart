@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

import 'helpers/test_instance.dart';

void main() {
  group('Admin Username', () {
    late String dataDir;
    late InstanceManager manager;

    setUp(() async {
      manager = TestInstanceHelper.createManager();
      dataDir = await Directory.systemTemp
          .createTemp('forgejo-admin-test-')
          .then((d) => d.path);
    });

    tearDown(() async {
      final dir = Directory(dataDir);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
      manager.dispose();
    });

    test('reserved username "admin" throws clear error', () async {
      final config = ForgejoInstanceConfig(
        version: 'latest',
        dataDir: dataDir,
        adminUsername: 'admin', // Reserved username
        adminPassword: 'admin123',
        adminEmail: 'admin@example.com',
      );

      // Should throw a clear error about reserved username
      expect(
        () => manager.createInstance(config),
        throwsA(
          isA<ForgejoException>().having(
            (e) => e.message,
            'message',
            contains('is reserved'),
          ),
        ),
      );
    });

    test('custom username works correctly', () async {
      final config = ForgejoInstanceConfig(
        version: 'latest',
        dataDir: dataDir,
        adminUsername: 'mycoolguy',
        adminPassword: 'admin123',
        adminEmail: 'admin@example.com',
      );

      final instance = await manager.createInstance(config);
      await instance.waitUntilReady();

      // Verify we can sign in with the custom credentials
      final client = instance.getClient(
        username: 'mycoolguy',
        password: 'admin123',
      );

      final user = await client.users.get('mycoolguy');
      expect(user.login, 'mycoolguy');

      client.dispose();
      await instance.stop();
    });
  });
}
