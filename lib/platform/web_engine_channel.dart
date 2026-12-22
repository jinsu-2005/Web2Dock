import 'package:flutter/services.dart';
import 'storage_channel.dart';

class BlockedRequestItem {
  final String url;
  final String host;
  final String reason;
  final String resourceType;
  final int timestamp;

  const BlockedRequestItem({
    required this.url,
    required this.host,
    required this.reason,
    required this.resourceType,
    required this.timestamp,
  });

  factory BlockedRequestItem.fromMap(Map<dynamic, dynamic> map) {
    return BlockedRequestItem(
      url: map['url'] as String? ?? '',
      host: map['host'] as String? ?? '',
      reason: map['reason'] as String? ?? '',
      resourceType: map['resourceType'] as String? ?? 'OTHER',
      timestamp: (map['timestamp'] as num?)?.toInt() ?? 0,
    );
  }
}

class WebLoadError {
  final String url;
  final int code;
  final String description;
  final bool isSsl;
  final String host;

  const WebLoadError({
    required this.url,
    required this.code,
    required this.description,
    this.isSsl = false,
    this.host = '',
  });
}

class VideoPiPResult {
  final bool entered;
  final String reason;

  const VideoPiPResult({required this.entered, this.reason = ''});
}

class WebEngineChannel {
  final int viewId;
  late final MethodChannel _channel;

  void Function(int)? onProgressChanged;
  void Function(String)? onTitleChanged;
  void Function(String)? onPageStarted;
  void Function(String)? onPageFinished;
  void Function(int)? onResourceBlocked;
  void Function(String url, String host, String reason)? onBlockedRedirect;
  void Function(WebLoadError error)? onLoadError;
  void Function(int activeMatch, int totalMatches)? onFindResult;
  void Function()? onEnterFullscreen;
  void Function()? onExitFullscreen;
  Future<bool> Function(String origin, List<String> resources)?
  onPermissionRequest;
  Future<bool> Function(String origin)? onGeolocationPermission;
  void Function(String permissionLabel, String origin)? onPermissionBlockedInOs;
  void Function(bool canGoBack, bool canGoForward)? onHistoryChanged;
  void Function()? onRenderProcessCrash;

  WebEngineChannel(this.viewId) {
    _channel = MethodChannel('io.github.jinsu2005.web2dock/engine_$viewId');
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    final args = call.arguments as Map<dynamic, dynamic>?;
    switch (call.method) {
      case 'onHistoryChanged':
        final canGoBack = args?['canGoBack'] as bool?;
        final canGoForward = args?['canGoForward'] as bool?;
        if (canGoBack != null && canGoForward != null) {
          onHistoryChanged?.call(canGoBack, canGoForward);
        }
        return null;
      case 'onRenderProcessGone':
        onRenderProcessCrash?.call();
        return null;
      case 'onProgressChanged':
        final progress = (args?['progress'] as num?)?.toInt();
        if (progress != null) onProgressChanged?.call(progress);
        return null;
      case 'onTitleChanged':
        final title = args?['title'] as String?;
        if (title != null) onTitleChanged?.call(title);
        return null;
      case 'onPageStarted':
        final url = args?['url'] as String?;
        if (url != null) onPageStarted?.call(url);
        return null;
      case 'onPageFinished':
        final url = args?['url'] as String?;
        if (url != null) onPageFinished?.call(url);
        return null;
      case 'onResourceBlocked':
        final count = (args?['blockedCount'] as num?)?.toInt();
        if (count != null) onResourceBlocked?.call(count);
        return null;
      case 'onBlockedRedirect':
      case 'onBlockedMainFrame':
        onBlockedRedirect?.call(
          args?['url'] as String? ?? '',
          args?['host'] as String? ?? '',
          args?['reason'] as String? ?? 'Blocked by Shield',
        );
        return null;
      case 'onLoadError':
        onLoadError?.call(
          WebLoadError(
            url: args?['url'] as String? ?? '',
            code: (args?['errorCode'] as num?)?.toInt() ?? -1,
            description: args?['description'] as String? ?? 'Failed to load page',
          ),
        );
        return null;
      case 'onSslError':
        onLoadError?.call(
          WebLoadError(
            url: args?['url'] as String? ?? '',
            code: -200,
            description:
                args?['reason'] as String? ?? 'Untrusted SSL certificate',
            isSsl: true,
            host: args?['host'] as String? ?? '',
          ),
        );
        return null;
      case 'onFindResult':
        onFindResult?.call(
          (args?['activeMatch'] as num?)?.toInt() ?? 0,
          (args?['totalMatches'] as num?)?.toInt() ?? 0,
        );
        return null;
      case 'onEnterFullscreen':
        onEnterFullscreen?.call();
        return null;
      case 'onExitFullscreen':
        onExitFullscreen?.call();
        return null;
      case 'onPermissionRequest':
        final origin = args?['origin'] as String?;
        final resources = (args?['resources'] as List?)?.cast<String>();
        if (origin != null &&
            resources != null &&
            onPermissionRequest != null) {
          return await onPermissionRequest!(origin, resources);
        }
        return false;
      case 'onGeolocationPermission':
        final origin = args?['origin'] as String?;
        if (origin != null && onGeolocationPermission != null) {
          return await onGeolocationPermission!(origin);
        }
        return false;
      case 'onPermissionBlockedInOs':
        final perm = args?['permission'] as String? ?? 'Permission';
        final origin = args?['origin'] as String? ?? '';
        onPermissionBlockedInOs?.call(perm, origin);
        return null;
      default:
        return null;
    }
  }

  Future<void> loadUrl(String url) =>
      _channel.invokeMethod('loadUrl', {'url': url});

  Future<bool> goBack() async =>
      await _channel.invokeMethod<bool>('goBack') ?? false;

  Future<bool> goForward() async =>
      await _channel.invokeMethod<bool>('goForward') ?? false;

  Future<void> reload() => _channel.invokeMethod('reload');

  Future<void> stopLoading() => _channel.invokeMethod('stopLoading');

  Future<bool> exitFullscreen() async =>
      await _channel.invokeMethod<bool>('exitFullscreen') ?? false;

  Future<void> pause() => _channel.invokeMethod('onPause');

  Future<void> resume() => _channel.invokeMethod('onResume');

  Future<VideoPiPResult> enterVideoPiP() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'enterVideoPiP',
      );
      return VideoPiPResult(
        entered: raw?['entered'] as bool? ?? false,
        reason: raw?['reason'] as String? ?? '',
      );
    } catch (_) {
      return const VideoPiPResult(entered: false, reason: 'error');
    }
  }

  Future<void> updateSettings({
    bool? shieldEnabled,
    bool? desktopMode,
    bool? jsEnabled,
    bool? cookiesEnabled,
    bool? thirdPartyCookiesEnabled,
    bool? forceDarkMode,
    bool? popupBlockingEnabled,
    String? customUserAgent,
    String? userAgentMode,
    bool? pinchToZoomEnabled,
    bool? openLinksExternally,
    bool? loadImagesEnabled,
    bool? backgroundPlaybackEnabled,
    bool? httpsOnlyEnabled,
    int? textZoom,
    bool reloadIfNeeded = true,
  }) async {
    final args = <String, dynamic>{'reloadIfNeeded': reloadIfNeeded};
    if (shieldEnabled != null) args['shieldEnabled'] = shieldEnabled;
    if (desktopMode != null) args['desktopMode'] = desktopMode;
    if (jsEnabled != null) args['jsEnabled'] = jsEnabled;
    if (cookiesEnabled != null) args['cookiesEnabled'] = cookiesEnabled;
    if (thirdPartyCookiesEnabled != null) {
      args['thirdPartyCookiesEnabled'] = thirdPartyCookiesEnabled;
    }
    if (forceDarkMode != null) args['forceDarkMode'] = forceDarkMode;
    if (popupBlockingEnabled != null) {
      args['popupBlockingEnabled'] = popupBlockingEnabled;
    }
    if (customUserAgent != null) args['customUserAgent'] = customUserAgent;
    if (userAgentMode != null) args['userAgentMode'] = userAgentMode;
    if (pinchToZoomEnabled != null) {
      args['pinchToZoomEnabled'] = pinchToZoomEnabled;
    }
    if (openLinksExternally != null) {
      args['openLinksExternally'] = openLinksExternally;
    }
    if (loadImagesEnabled != null) {
      args['loadImagesEnabled'] = loadImagesEnabled;
    }
    if (backgroundPlaybackEnabled != null) {
      args['backgroundPlaybackEnabled'] = backgroundPlaybackEnabled;
    }
    if (httpsOnlyEnabled != null) args['httpsOnlyEnabled'] = httpsOnlyEnabled;
    if (textZoom != null) args['textZoom'] = textZoom;
    await _channel.invokeMethod('updateSettings', args);
  }

  Future<void> findInPage(String query) =>
      _channel.invokeMethod('findInPage', {'query': query});

  Future<void> findNext({bool forward = true}) =>
      _channel.invokeMethod('findNext', {'forward': forward});

  Future<void> clearMatches() => _channel.invokeMethod('clearMatches');

  Future<List<BlockedRequestItem>> getBlockedRequests() async {
    final raw = await _channel.invokeListMethod<dynamic>('getBlockedRequests');
    if (raw == null) return const [];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(BlockedRequestItem.fromMap)
        .toList();
  }

  Future<void> addWhitelistHost(String host) =>
      _channel.invokeMethod('addWhitelistHost', {'host': host});

  Future<void> removeWhitelistHost(String host) =>
      _channel.invokeMethod('removeWhitelistHost', {'host': host});

  Future<void> allowHttpHost(String host, String url) =>
      _channel.invokeMethod('allowHttpHost', {'host': host, 'url': url});

  Future<void> openExternalBrowser([String? url]) =>
      _channel.invokeMethod('openExternalBrowser', {'url': url});

  static Future<bool> clearData(String profileId) =>
      StorageChannel.clearProfileData(profileId);
}
