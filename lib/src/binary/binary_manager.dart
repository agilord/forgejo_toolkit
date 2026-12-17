import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../exceptions.dart';
import 'version.dart';

/// Downloads, verifies and caches Forgejo binaries.
class BinaryManager {
  /// Directory where binaries are cached
  final String cacheDir;

  final http.Client _httpClient;
  final bool _ownsHttpClient;

  /// A given [httpClient] stays owned by the caller: [dispose] does not
  /// close it.
  BinaryManager({String? cacheDir, http.Client? httpClient})
    : cacheDir = cacheDir ?? _defaultCacheDir(),
      _httpClient = httpClient ?? http.Client(),
      _ownsHttpClient = httpClient == null;

  /// The default cache directory: `$XDG_CACHE_HOME/forgejo_toolkit` (or
  /// `~/.cache/forgejo_toolkit`), shared by all projects of the user.
  static String _defaultCacheDir() {
    final env = Platform.environment;
    final xdg = env['XDG_CACHE_HOME'];
    final home = env['HOME'];
    final base = xdg != null && xdg.isNotEmpty
        ? xdg
        : home != null && home.isNotEmpty
        ? p.join(home, '.cache')
        : p.join(Directory.current.path, '.dart_tool');
    return p.join(base, 'forgejo_toolkit');
  }

  /// The path of the binary for [version], downloaded if not cached.
  ///
  /// `latest` is resolved to a concrete version first; if that fails (e.g.
  /// offline), the newest cached version is used.
  Future<String> getBinary({String version = 'latest'}) async {
    if (!VersionResolver.isValidVersion(version)) {
      throw ForgejoException('Invalid version format: $version');
    }

    final resolved = version == 'latest'
        ? await _resolveLatest()
        : _normalize(version);

    if (isCached(resolved)) {
      return getCachedPath(resolved);
    }

    return await _downloadBinary(resolved);
  }

  static String _normalize(String version) =>
      version.startsWith('v') ? version.substring(1) : version;

  Future<String> _resolveLatest() async {
    try {
      return await VersionResolver.getLatestVersion(httpClient: _httpClient);
    } on ForgejoException {
      final cached = cachedVersions();
      if (cached.isEmpty) rethrow;
      return cached.last;
    }
  }

  /// Versions that are present in the cache, sorted ascending.
  List<String> cachedVersions() {
    final dir = Directory(p.join(cacheDir, 'versions'));
    if (!dir.existsSync()) return [];
    final versions = [
      for (final e in dir.listSync().whereType<Directory>())
        if (VersionResolver.isValidVersion(p.basename(e.path)) &&
            p.basename(e.path) != 'latest' &&
            isCached(p.basename(e.path)))
          p.basename(e.path),
    ];
    versions.sort(VersionResolver.compare);
    return versions;
  }

  /// Whether [version] is cached.
  bool isCached(String version) {
    final binaryPath = getCachedPath(version);
    return File(binaryPath).existsSync();
  }

  /// The cache path of the binary for [version].
  String getCachedPath(String version) {
    if (version == 'latest' || !VersionResolver.isValidVersion(version)) {
      throw ForgejoException('Invalid version format: $version');
    }
    return p.join(cacheDir, 'versions', _normalize(version), 'forgejo');
  }

  /// The architecture suffix of Forgejo's Linux release assets.
  static String get _arch {
    if (Abi.current() == Abi.linuxX64) return 'amd64';
    if (Abi.current() == Abi.linuxArm64) return 'arm64';
    throw ForgejoException('Unsupported platform: ${Abi.current()}');
  }

  /// Downloads a binary, verifies its SHA-256 checksum and caches it.
  Future<String> _downloadBinary(String version) async {
    try {
      final arch = _arch;
      final url = VersionResolver.getDownloadUrl(version, arch: arch);
      final expected = await _fetchChecksum('$url.sha256');
      final targetPath = getCachedPath(version);
      await Directory(p.dirname(targetPath)).create(recursive: true);

      // Download to a temporary file and rename, so a partial binary is never
      // left at the cached path.
      final tmp = File('$targetPath.$pid-${Random().nextInt(1 << 32)}.tmp');
      try {
        final response = await _httpClient.send(
          http.Request('GET', Uri.parse(url)),
        );
        if (response.statusCode != 200) {
          throw ForgejoApiException(
            'Failed to download Forgejo binary',
            statusCode: response.statusCode,
          );
        }
        await response.stream.pipe(tmp.openWrite());
        final digest = await sha256.bind(tmp.openRead()).first;
        if (digest.toString() != expected) {
          throw ForgejoException(
            'Checksum mismatch for the Forgejo $version download',
          );
        }
        final chmod = await Process.run('chmod', ['+x', tmp.path]);
        if (chmod.exitCode != 0) {
          throw ForgejoException(
            'Failed to make the Forgejo binary executable',
            cause: chmod.stderr.toString(),
          );
        }
        await tmp.rename(targetPath);
      } finally {
        if (await tmp.exists()) await tmp.delete();
      }
      return targetPath;
    } catch (e, st) {
      if (e is ForgejoException) rethrow;
      throw ForgejoException(
        'Failed to download binary for version $version',
        cause: e,
        stackTrace: st,
      );
    }
  }

  /// The SHA-256 (lowercase hex) from a `<hash>  <file name>` checksum file.
  Future<String> _fetchChecksum(String url) async {
    final response = await _httpClient.get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw ForgejoApiException(
        'Failed to fetch the checksum of the Forgejo binary',
        statusCode: response.statusCode,
      );
    }
    return response.body.trim().split(RegExp(r'\s+')).first.toLowerCase();
  }

  /// Deletes the whole cache.
  Future<void> clearCache() async {
    final dir = Directory(cacheDir);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  /// Deletes the cached [version].
  Future<void> clearVersion(String version) async {
    final binaryPath = getCachedPath(version);
    final versionDir = p.dirname(binaryPath);
    final dir = Directory(versionDir);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  /// Closes the HTTP client, unless it was passed in.
  void dispose() {
    if (_ownsHttpClient) _httpClient.close();
  }
}
