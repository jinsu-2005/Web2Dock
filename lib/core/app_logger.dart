import 'dart:developer' as developer;

/// Structured logger for Web2Dock, replacing silent catch blocks and raw prints.
class AppLogger {
  AppLogger._();

  static void info(String tag, String message) {
    developer.log(message, name: 'Web2Dock.$tag', level: 800);
  }

  static void warn(String tag, String message, [Object? error]) {
    developer.log(message, name: 'Web2Dock.$tag', level: 900, error: error);
  }

  static void error(String tag, String message, [Object? error, StackTrace? stack]) {
    developer.log(
      message,
      name: 'Web2Dock.$tag',
      level: 1000,
      error: error,
      stackTrace: stack,
    );
  }
}
