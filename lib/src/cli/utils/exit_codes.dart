/// Exit codes of the command line tool (usage follows `sysexits.h`).
abstract final class ExitCodes {
  static const int success = 0;
  static const int failure = 1;

  /// Command line usage error (`EX_USAGE`).
  static const int usage = 64;
}
