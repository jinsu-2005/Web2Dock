import 'package:flutter/services.dart';
import '../core/app_logger.dart';

/// Platform bridge for Web2Dock system utilities: PiP, task descriptions,
/// biometrics, Private DNS status detection, and Custom Tabs URLs.
class SystemChannel {
  SystemChannel._();

  static const MethodChannel _channel = MethodChannel('io.github.jinsu2005.web2dock/system');

  static void Function(bool isInPiP)? _pipListener;

  static void setPiPListener(void Function(bool isInPiP)? listener) {
    _pipListener = listener;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPiPModeChanged') {
        final active = call.arguments as bool? ?? false;
        _pipListener?.call(active);
      }
    });
  }

  static Future<bool> enterPiP() async {
    try {
      return await _channel.invokeMethod<bool>('enterPiP') ?? false;
    } catch (e) {
      AppLogger.warn('SystemChannel', 'enterPiP failed', e);
      return false;
    }
  }

  static Future<void> updateTaskDescription({
    required String label,
    required String themeColor,
    String faviconUrl = '',
    String customIconPath = '',
  }) async {
    try {
      await _channel.invokeMethod('updateTaskDescription', {
        'label': label,
        'themeColor': themeColor,
        'faviconUrl': faviconUrl,
        'customIconPath': customIconPath,
      });
    } catch (e) {
      AppLogger.warn('SystemChannel', 'updateTaskDescription failed', e);
    }
  }

  static Future<bool> isBiometricAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isBiometricAvailable') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> authenticateBiometric({
    String title = 'Unlock WebApp',
    String subtitle = 'Authenticate to open this locked app',
  }) async {
    try {
      return await _channel.invokeMethod<bool>('authenticateBiometric', {
            'title': title,
            'subtitle': subtitle,
          }) ??
          false;
    } catch (e) {
      AppLogger.warn('SystemChannel', 'authenticateBiometric failed', e);
      return false;
    }
  }

  static Future<PrivateDnsStatus> getPrivateDnsStatus() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getPrivateDnsStatus');
      return PrivateDnsStatus(
        supported: raw?['supported'] as bool? ?? false,
        active: raw?['active'] as bool? ?? false,
        server: raw?['server'] as String? ?? '',
      );
    } catch (_) {
      return const PrivateDnsStatus(supported: false, active: false, server: '');
    }
  }

  static Future<bool> isMultiProfileSupported() async {
    try {
      return await _channel.invokeMethod<bool>('isMultiProfileSupported') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openUrl(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
    } catch (e) {
      AppLogger.warn('SystemChannel', 'openUrl failed', e);
      return false;
    }
  }

  static Future<bool> openNetworkSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openNetworkSettings') ?? false;
    } catch (e) {
      AppLogger.warn('SystemChannel', 'openNetworkSettings failed', e);
      return false;
    }
  }
}

class PrivateDnsStatus {
  final bool supported;
  final bool active;
  final String server;

  const PrivateDnsStatus({
    required this.supported,
    required this.active,
    required this.server,
  });
}
