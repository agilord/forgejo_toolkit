import 'dart:convert';

import 'package:http/http.dart' as http;

import '../exceptions.dart';

/// Forgejo versions and download URLs (internal, not exported).
abstract final class VersionResolver {
  /// Release asset name for [version] on [arch] (`amd64` or `arm64`).
  static String assetName(String version, String arch) =>
      'forgejo-${_strip(version)}-linux-$arch';

  /// Codeberg download URL for a concrete [version]; append `.sha256` for
  /// the checksum file.
  static String getDownloadUrl(String version, {String arch = 'amd64'}) =>
      'https://codeberg.org/forgejo/forgejo/releases/download/'
      'v${_strip(version)}/${assetName(version, arch)}';

  static String _strip(String version) =>
      version.startsWith('v') ? version.substring(1) : version;

  /// The latest release on Codeberg, using [httpClient] if given.
  static Future<String> getLatestVersion({http.Client? httpClient}) async {
    final client = httpClient ?? http.Client();
    try {
      final response = await client.get(
        Uri.parse(
          'https://codeberg.org/api/v1/repos/forgejo/forgejo/releases/latest',
        ),
      );
      if (response.statusCode != 200) {
        throw ForgejoApiException(
          'Failed to resolve latest Forgejo version',
          statusCode: response.statusCode,
        );
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final tagName = data['tag_name'] as String?;
      if (tagName == null) {
        throw ForgejoException('Latest release has no tag name');
      }
      return _strip(tagName);
    } catch (e, st) {
      if (e is ForgejoException) rethrow;
      throw ForgejoException(
        'Failed to resolve latest Forgejo version',
        cause: e,
        stackTrace: st,
      );
    } finally {
      if (httpClient == null) client.close();
    }
  }

  /// Compares versions numerically; a `-suffix` pre-release sorts before its
  /// release.
  static int compare(String a, String b) {
    List<int> nums(String v) => v
        .replaceFirst(RegExp(r'^v'), '')
        .split('-')
        .first
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();
    final x = nums(a), y = nums(b);
    for (var i = 0; i < 3; i++) {
      final c = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
      if (c != 0) return c;
    }
    return (a.contains('-') ? 0 : 1).compareTo(b.contains('-') ? 0 : 1);
  }

  /// Whether [version] is `latest` or `[v]major.minor.patch[-suffix]`.
  static bool isValidVersion(String version) {
    if (version == 'latest') return true;

    final versionNum = version.startsWith('v') ? version.substring(1) : version;

    final pattern = RegExp(r'^\d+\.\d+\.\d+(-[\w.]+)?$');
    return pattern.hasMatch(versionNum);
  }
}
