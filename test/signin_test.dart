@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import 'helpers/test_instance.dart';

void main() {
  group('Sign In Test', () {
    late String dataDir;
    late InstanceManager manager;

    setUp(() async {
      manager = TestInstanceHelper.createManager();
      dataDir = await Directory.systemTemp
          .createTemp('forgejo-signin-test-')
          .then((d) => d.path);
    });

    tearDown(() async {
      final dir = Directory(dataDir);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
      manager.dispose();
    });

    test('can access sign-in page and authenticate via API', () async {
      final config = ForgejoInstanceConfig(
        version: 'latest',
        dataDir: dataDir,
        adminUsername: 'signintest',
        adminPassword: 'testpass123',
        adminEmail: 'signin@example.com',
      );

      final instance = await manager.createInstance(config);
      await instance.waitUntilReady();

      // Test 1: Can we access the sign-in page?
      final signInPageResponse = await http.get(
        Uri.parse('${instance.baseUrl}/user/login'),
      );
      expect(signInPageResponse.statusCode, 200);

      // Test 2: Can we authenticate via API?
      final client = instance.getClient(
        username: 'signintest',
        password: 'testpass123',
      );

      final user = await client.users.get('signintest');
      expect(user.login, 'signintest');

      // Test 3: Can we make multiple requests without crashing?
      for (var i = 0; i < 5; i++) {
        final userInfo = await client.users.get('signintest');
        expect(userInfo.login, 'signintest');
      }

      client.dispose();
      await instance.stop();
    });
  });
}
