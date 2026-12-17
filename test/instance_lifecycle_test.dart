@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

import 'helpers/test_instance.dart';

void main() {
  group('Instance Lifecycle', () {
    late String dataDir;
    late InstanceManager manager;

    setUp(() async {
      manager = TestInstanceHelper.createManager();
      // Create a persistent temp directory for this test
      dataDir = await Directory.systemTemp
          .createTemp('forgejo-lifecycle-test-')
          .then((d) => d.path);
    });

    tearDown(() async {
      // Clean up the data directory
      final dir = Directory(dataDir);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
      manager.dispose();
    });

    test('create, stop, and restart instance', () async {
      // Step 1: Create a new instance
      final createConfig = ForgejoInstanceConfig(
        version: 'latest',
        dataDir: dataDir,
        adminUsername: 'testadmin',
        adminPassword: 'admin123',
        adminEmail: 'admin@example.com',
      );

      final instance1 = await manager.createInstance(createConfig);
      await instance1.waitUntilReady();

      // Verify instance is accessible with admin credentials
      final client1 = instance1.getClient(
        username: 'testadmin',
        password: 'admin123',
      );
      final user1 = await client1.users.get('testadmin');
      expect(user1.login, 'testadmin');
      expect(user1.email, 'admin@example.com');

      final port1 = instance1.port;
      final baseUrl1 = instance1.baseUrl;

      client1.dispose();

      // Step 2: Stop the instance
      await instance1.stop();

      // Verify process is stopped
      expect(instance1.process, isNull);

      // Step 3: Start the existing instance
      final startConfig = ForgejoStartConfig(
        dataDir: dataDir,
        version: 'latest',
      );

      final instance2 = await manager.startInstance(startConfig);
      await instance2.waitUntilReady();

      // Verify instance is accessible with same admin credentials
      final client2 = instance2.getClient(
        username: 'testadmin',
        password: 'admin123',
      );
      final user2 = await client2.users.get('testadmin');
      expect(user2.login, 'testadmin');
      expect(user2.email, 'admin@example.com');

      // Verify same port is used (from existing config)
      expect(instance2.port, port1);
      expect(instance2.baseUrl, baseUrl1);

      // Verify same data directory
      expect(instance2.dataDir, dataDir);

      client2.dispose();
      await instance2.stop();
    });

    test('restarted instance preserves data', () async {
      // Create instance with a repository
      final createConfig = ForgejoInstanceConfig(
        version: 'latest',
        dataDir: dataDir,
        adminUsername: 'testadmin',
        adminPassword: 'admin123',
        adminEmail: 'admin@example.com',
      );

      final instance1 = await manager.createInstance(createConfig);
      await instance1.waitUntilReady();

      final client1 = instance1.getClient(
        username: 'testadmin',
        password: 'admin123',
      );

      // Create a test repository
      final repo = await client1.repos.createCurrentUserRepo(
        CreateRepoOption(
          name: 'test-repo',
          description: 'Test repository for lifecycle test',
          autoInit: true,
        ),
      );
      expect(repo.name, 'test-repo');

      final repoId = repo.id;
      client1.dispose();
      await instance1.stop();

      // Restart the instance
      final startConfig = ForgejoStartConfig(
        dataDir: dataDir,
        version: 'latest',
      );

      final instance2 = await manager.startInstance(startConfig);
      await instance2.waitUntilReady();

      final client2 = instance2.getClient(
        username: 'testadmin',
        password: 'admin123',
      );

      // Verify the repository still exists
      final repos = await client2.repos.currentListRepos();
      expect(repos.length, greaterThanOrEqualTo(1));

      final foundRepo = repos.firstWhere((r) => r.name == 'test-repo');
      expect(foundRepo.id, repoId);
      expect(foundRepo.description, 'Test repository for lifecycle test');

      client2.dispose();
      await instance2.stop();
    });

    test('multiple restarts work correctly', () async {
      // Create instance
      final createConfig = ForgejoInstanceConfig(
        version: 'latest',
        dataDir: dataDir,
        adminUsername: 'testadmin',
        adminPassword: 'admin123',
        adminEmail: 'admin@example.com',
      );

      final instance1 = await manager.createInstance(createConfig);
      await instance1.waitUntilReady();
      final originalPort = instance1.port;
      await instance1.stop();

      // Restart multiple times
      for (var i = 0; i < 3; i++) {
        final startConfig = ForgejoStartConfig(
          dataDir: dataDir,
          version: 'latest',
        );

        final instance = await manager.startInstance(startConfig);
        await instance.waitUntilReady();

        // Verify same port across all restarts
        expect(instance.port, originalPort);

        // Verify admin credentials still work
        final client = instance.getClient(
          username: 'testadmin',
          password: 'admin123',
        );
        final user = await client.users.get('testadmin');
        expect(user.login, 'testadmin');

        client.dispose();
        await instance.stop();
      }
    });

    test('an explicitly requested port that is taken fails fast', () async {
      final blocker = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      addTearDown(blocker.close);

      await expectLater(
        manager.createInstance(
          ForgejoInstanceConfig(
            version: 'latest',
            dataDir: dataDir,
            port: blocker.port,
            adminUsername: 'testadmin',
            adminPassword: 'admin123',
            adminEmail: 'admin@example.com',
          ),
        ),
        throwsA(
          isA<ForgejoException>()
              .having((e) => e.message, 'message', contains('could not bind'))
              .having((e) => '${e.cause}', 'cause', contains('already in use')),
        ),
      );
    }, timeout: const Timeout(Duration(minutes: 2)));

    test(
      'reusing a data directory requires an explicit admin password',
      () async {
        final first = await manager.createInstance(
          ForgejoInstanceConfig(
            dataDir: dataDir,
            adminUsername: 'testadmin',
            adminPassword: 'admin123',
          ),
        );
        await first.stop();

        await expectLater(
          manager.createInstance(
            ForgejoInstanceConfig(dataDir: dataDir, adminUsername: 'testadmin'),
          ),
          throwsA(
            isA<ForgejoException>().having(
              (e) => e.message,
              'message',
              contains('already holds an instance'),
            ),
          ),
        );
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  });
}
