import 'package:flutter/services.dart';
import '../core/app_logger.dart';

/// Platform bridge for Web2Dock system utilities: PiP, task descriptions,
/// biometrics, OS permissions, DNS pre-resolution, Private DNS status, and Custom Tabs.
class SystemChannel {
  SystemChannel._();

  static const MethodChannel _channel = MethodChannel(
    'io.github.jinsu2005.web2dock/system',
  );

  static void Function(bool isInPiP)? _pipListener;
  static void Function(String url)? _catalogDeepLinkListener;
  static bool _handlerRegistered = false;

  static void _ensureHandler() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPiPModeChanged') {
        final active = call.arguments as bool? ?? false;
        _pipListener?.call(active);
      } else if (call.method == 'onCatalogFeedDeepLink') {
        final url = call.arguments as String?;
        if (url != null && url.isNotEmpty) {
          _catalogDeepLinkListener?.call(url);
        }
      }
    });
  }

  static void setPiPListener(void Function(bool isInPiP)? listener) {
    _pipListener = listener;
    _ensureHandler();
  }

  static void setCatalogDeepLinkListener(void Function(String url)? listener) {
    _catalogDeepLinkListener = listener;
    _ensureHandler();
  }

  static Future<String?> getInitialCatalogUrl() async {
    try {
      return await _channel.invokeMethod<String?>('getInitialCatalogUrl');
    } catch (_) {
      return null;
    }
  }

  /// Opens Android's Scoped Storage document picker to read a `.json` file
  /// cleanly without requesting any storage permissions.
  static Future<PickedJsonFile?> pickJsonFile() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'pickJsonFile',
      );
      if (raw == null) return null;
      final content = raw['content'] as String?;
      if (content == null || content.isEmpty) return null;
      return PickedJsonFile(
        name: (raw['name'] as String?) ?? 'catalog.json',
        content: content,
      );
    } catch (e) {
      AppLogger.warn('SystemChannel', 'pickJsonFile failed', e);
      return null;
    }
  }

  static Future<bool> enterPiP({int width = 16, int height = 9}) async {
    try {
      return await _channel.invokeMethod<bool>('enterPiP', {
            'width': width,
            'height': height,
          }) ??
          false;
    } catch (e) {
      AppLogger.warn('SystemChannel', 'enterPiP failed', e);
      return false;
    }
  }

  static Future<void> preResolveHost(String host) async {
    if (host.trim().isEmpty) return;
    try {
      await _channel.invokeMethod('preResolveHost', {'host': host.trim()});
    } catch (_) {}
  }

  /// Returns live Android OS permission states (`granted`, `not_asked`, `denied`, `permanently_denied`).
  static Future<Map<String, String>> getOsPermissionStatuses() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getOsPermissionStatuses',
      );
      if (raw == null) return const {};
      return raw.map((k, v) => MapEntry(k, v?.toString() ?? 'not_asked'));
    } catch (_) {
      return const {};
    }
  }

  /// Requests a single Android OS permission group (`Camera`, `Microphone`, `Location`).
  static Future<String> requestOsPermission(String resource) async {
    try {
      return await _channel.invokeMethod<String>('requestOsPermission', {
            'resource': resource,
          }) ??
          'denied';
    } catch (_) {
      return 'denied';
    }
  }

  static Future<bool> openAppSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openAppSettings') ?? false;
    } catch (e) {
      AppLogger.warn('SystemChannel', 'openAppSettings failed', e);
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
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getPrivateDnsStatus',
      );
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
      return await _channel.invokeMethod<bool>('isMultiProfileSupported') ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openUrl(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', {'url': url}) ??
          false;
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

class PickedJsonFile {
  final String name;
  final String content;

  const PickedJsonFile({required this.name, required this.content});
}
