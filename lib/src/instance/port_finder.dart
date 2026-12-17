import 'dart:io';
import 'dart:math';

import '../exceptions.dart';

/// Finds free local ports.
abstract final class PortFinder {
  static final _random = Random();

  /// A free port in [start]..[end]; the default range is below Linux's
  /// ephemeral ports, so outgoing connections don't take it.
  static Future<int> findAvailablePort({
    int start = 20000,
    int end = 32000,
  }) async {
    // A random start avoids collisions between parallel callers.
    final offset = _random.nextInt(end - start);

    for (var i = 0; i < (end - start); i++) {
      final port = start + ((offset + i) % (end - start));
      if (await isPortAvailable(port)) {
        return port;
      }
    }

    throw ForgejoException('No available ports found in range $start-$end');
  }

  /// Whether [port] can be bound on the loopback address.
  static Future<bool> isPortAvailable(int port) async {
    try {
      final server = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        port,
      );
      await server.close();
      return true;
    } catch (e) {
      return false;
    }
  }
}
