@Timeout(Duration(minutes: 10))
library;

import 'package:forgejo_toolkit/src/binary/version.dart';
import 'package:test/test.dart';

void main() {
  group('Version Resolution', () {
    test('get latest version', () async {
      final version = await VersionResolver.getLatestVersion();
      expect(version, isNotEmpty);
      expect(VersionResolver.isValidVersion(version), isTrue);
    });

    test('validate version format', () {
      expect(VersionResolver.isValidVersion('9.0.1'), isTrue);
      expect(VersionResolver.isValidVersion('v9.0.1'), isTrue);
      expect(VersionResolver.isValidVersion('latest'), isTrue);
      expect(VersionResolver.isValidVersion('invalid'), isFalse);
    });

    test('get download URL', () {
      final url = VersionResolver.getDownloadUrl('v9.0.1');
      expect(
        url,
        'https://codeberg.org/forgejo/forgejo/releases/download/v9.0.1/'
        'forgejo-9.0.1-linux-amd64',
      );
      expect(
        VersionResolver.getDownloadUrl('9.0.1', arch: 'arm64'),
        endsWith('forgejo-9.0.1-linux-arm64'),
      );
    });

    test('compare versions', () {
      expect(VersionResolver.compare('1.2.3', 'v1.2.3'), 0);
      expect(VersionResolver.compare('1.10.0', '1.9.9'), greaterThan(0));
      expect(VersionResolver.compare('2.0.0-rc1', '2.0.0'), lessThan(0));
    });
  });
}
