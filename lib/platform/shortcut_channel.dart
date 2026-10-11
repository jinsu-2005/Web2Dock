import 'package:flutter/services.dart';
import '../core/app_logger.dart';

/// Communication channel between Flutter and Android for pinned home screen shortcuts.
class ShortcutChannel {
  ShortcutChannel._();

  static const MethodChannel _channel = MethodChannel('io.github.jinsu2005.web2dock/shortcut');

  static void Function(String)? _onLaunchListener;

  static void setLaunchListener(void Function(String) listener) {
    _onLaunchListener = listener;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onLaunchApp') {
        final appId = call.arguments as String?;
        if (appId != null && _onLaunchListener != null) {
          _onLaunchListener!(appId);
        }
      }
    });
  }

  static Future<String> pinShortcut({
    required String appId,
    required String appName,
    required String themeColor,
    required String faviconUrl,
    String customIconPath = '',
  }) async {
    try {
      final status = await _channel.invokeMethod<String>('pinShortcut', {
        'appId': appId,
        'appName': appName,
        'themeColor': themeColor,
        'faviconUrl': faviconUrl,
        'customIconPath': customIconPath,
      });
      return status ?? 'FAILED';
    } catch (e) {
      AppLogger.warn('ShortcutChannel', 'pinShortcut failed', e);
      return 'ERROR_${e.toString()}';
    }
  }

  static Future<void> disableShortcut(String appId) async {
    try {
      await _channel.invokeMethod('disableShortcut', {'appId': appId});
    } catch (e) {
      AppLogger.warn('ShortcutChannel', 'disableShortcut failed', e);
    }
  }

  static Future<String?> getInitialAppId() async {
    try {
      return await _channel.invokeMethod<String?>('getInitialAppId');
    } catch (_) {
      return null;
    }
  }
}
