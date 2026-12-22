import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../../platform/web_engine_channel.dart';

/// Embeds the native Android WebView via Hybrid Composition (`PlatformViewLink`).
///
/// Updates settings dynamically via [WebEngineChannel.updateSettings] without
/// destroying or recreating the underlying WebView instance.
class WebEngineView extends StatefulWidget {
  final String initialUrl;
  final String profileId;
  final bool isIncognito;
  final bool shieldEnabled;
  final bool desktopMode;
  final bool jsEnabled;
  final bool cookiesEnabled;
  final bool thirdPartyCookiesEnabled;
  final bool hardwareAccelerationEnabled;
  final bool forceDarkMode;
  final bool popupBlockingEnabled;
  final String customUserAgent;
  final String userAgentMode;
  final bool pinchToZoomEnabled;
  final bool openLinksExternally;
  final bool loadImagesEnabled;
  final bool twoFingerReloadEnabled;
  final bool backgroundPlaybackEnabled;
  final bool httpsOnlyEnabled;
  final int textZoom;
  final List<String> whitelistedHosts;

  final ValueChanged<int>? onProgressChanged;
  final ValueChanged<String>? onTitleChanged;
  final ValueChanged<String>? onPageStarted;
  final ValueChanged<String>? onPageFinished;
  final ValueChanged<int>? onResourceBlocked;
  final void Function(String url, String host, String reason)? onBlockedRedirect;
  final ValueChanged<WebLoadError>? onLoadError;
  final void Function(int activeMatch, int totalMatches)? onFindResult;
  final VoidCallback? onEnterFullscreen;
  final VoidCallback? onExitFullscreen;
  final Future<bool> Function(String origin, List<String> resources)? onPermissionRequest;
  final Future<bool> Function(String origin)? onGeolocationPermission;
  final void Function(String permissionLabel, String origin)? onPermissionBlockedInOs;
  final ValueChanged<WebEngineChannel>? onChannelCreated;
  final void Function(bool canGoBack, bool canGoForward)? onHistoryChanged;
  final VoidCallback? onRenderProcessCrash;

  const WebEngineView({
    super.key,
    required this.initialUrl,
    required this.profileId,
    this.isIncognito = false,
    this.shieldEnabled = true,
    this.desktopMode = false,
    this.jsEnabled = true,
    this.cookiesEnabled = true,
    this.thirdPartyCookiesEnabled = true,
    this.hardwareAccelerationEnabled = true,
    this.forceDarkMode = false,
    this.popupBlockingEnabled = true,
    this.customUserAgent = '',
    this.userAgentMode = 'defaultAgent',
    this.pinchToZoomEnabled = true,
    this.openLinksExternally = false,
    this.loadImagesEnabled = true,
    this.twoFingerReloadEnabled = false,
    this.backgroundPlaybackEnabled = false,
    this.httpsOnlyEnabled = true,
    this.textZoom = 100,
    this.whitelistedHosts = const [],
    this.onProgressChanged,
    this.onTitleChanged,
    this.onPageStarted,
    this.onPageFinished,
    this.onResourceBlocked,
    this.onBlockedRedirect,
    this.onLoadError,
    this.onFindResult,
    this.onEnterFullscreen,
    this.onExitFullscreen,
    this.onPermissionRequest,
    this.onGeolocationPermission,
    this.onPermissionBlockedInOs,
    this.onChannelCreated,
    this.onHistoryChanged,
    this.onRenderProcessCrash,
  });

  @override
  State<WebEngineView> createState() => _WebEngineViewState();
}

class _WebEngineViewState extends State<WebEngineView> {
  WebEngineChannel? _channel;

  int _activePointers = 0;
  double _twoFingerStartY = 0;
  bool _twoFingerReloaded = false;
  static const double _reloadThreshold = 80.0;

  @override
  void dispose() {
    _channel?.dispose();
    _channel = null;
    super.dispose();
  }

  void _onPlatformViewCreated(int id) {
    _channel?.dispose();
    final channel = WebEngineChannel(id);
    _channel = channel;
    _attachCallbacks(channel);
    widget.onChannelCreated?.call(channel);
  }

  void _attachCallbacks(WebEngineChannel channel) {
    channel.onProgressChanged = widget.onProgressChanged;
    channel.onTitleChanged = widget.onTitleChanged;
    channel.onPageStarted = widget.onPageStarted;
    channel.onPageFinished = widget.onPageFinished;
    channel.onResourceBlocked = widget.onResourceBlocked;
    channel.onBlockedRedirect = widget.onBlockedRedirect;
    channel.onLoadError = widget.onLoadError;
    channel.onFindResult = widget.onFindResult;
    channel.onEnterFullscreen = widget.onEnterFullscreen;
    channel.onExitFullscreen = widget.onExitFullscreen;
    channel.onPermissionRequest = widget.onPermissionRequest;
    channel.onGeolocationPermission = widget.onGeolocationPermission;
    channel.onPermissionBlockedInOs = widget.onPermissionBlockedInOs;
    channel.onHistoryChanged = widget.onHistoryChanged;
    channel.onRenderProcessCrash = widget.onRenderProcessCrash;
  }

  @override
  void didUpdateWidget(WebEngineView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ch = _channel;
    if (ch == null) return;
    _attachCallbacks(ch);

    final changed = widget.shieldEnabled != oldWidget.shieldEnabled ||
        widget.desktopMode != oldWidget.desktopMode ||
        widget.jsEnabled != oldWidget.jsEnabled ||
        widget.cookiesEnabled != oldWidget.cookiesEnabled ||
        widget.thirdPartyCookiesEnabled != oldWidget.thirdPartyCookiesEnabled ||
        widget.forceDarkMode != oldWidget.forceDarkMode ||
        widget.popupBlockingEnabled != oldWidget.popupBlockingEnabled ||
        widget.customUserAgent != oldWidget.customUserAgent ||
        widget.userAgentMode != oldWidget.userAgentMode ||
        widget.pinchToZoomEnabled != oldWidget.pinchToZoomEnabled ||
        widget.openLinksExternally != oldWidget.openLinksExternally ||
        widget.loadImagesEnabled != oldWidget.loadImagesEnabled ||
        widget.backgroundPlaybackEnabled != oldWidget.backgroundPlaybackEnabled ||
        widget.httpsOnlyEnabled != oldWidget.httpsOnlyEnabled ||
        widget.textZoom != oldWidget.textZoom;

    if (changed) {
      ch.updateSettings(
        shieldEnabled: widget.shieldEnabled,
        desktopMode: widget.desktopMode,
        jsEnabled: widget.jsEnabled,
        cookiesEnabled: widget.cookiesEnabled,
        thirdPartyCookiesEnabled: widget.thirdPartyCookiesEnabled,
        forceDarkMode: widget.forceDarkMode,
        popupBlockingEnabled: widget.popupBlockingEnabled,
        customUserAgent: widget.customUserAgent,
        userAgentMode: widget.userAgentMode,
        pinchToZoomEnabled: widget.pinchToZoomEnabled,
        openLinksExternally: widget.openLinksExternally,
        loadImagesEnabled: widget.loadImagesEnabled,
        backgroundPlaybackEnabled: widget.backgroundPlaybackEnabled,
        httpsOnlyEnabled: widget.httpsOnlyEnabled,
        textZoom: widget.textZoom,
      );
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    _activePointers++;
    if (_activePointers == 2) {
      _twoFingerStartY = event.position.dy;
      _twoFingerReloaded = false;
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!widget.twoFingerReloadEnabled) return;
    if (_activePointers == 2 && !_twoFingerReloaded) {
      if (event.position.dy - _twoFingerStartY > _reloadThreshold) {
        _twoFingerReloaded = true;
        _channel?.reload();
        HapticFeedback.mediumImpact();
      }
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _activePointers = (_activePointers - 1).clamp(0, 10);
    if (_activePointers < 2) _twoFingerReloaded = false;
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _activePointers = (_activePointers - 1).clamp(0, 10);
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return Center(
        child: Text(
          'Web2Dock WebView is only supported on Android.',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    }

    const viewType = 'web2dock_webview';
    final creationParams = <String, dynamic>{
      'initialUrl': widget.initialUrl,
      'profileId': widget.profileId,
      'isIncognito': widget.isIncognito,
      'shieldEnabled': widget.shieldEnabled,
      'desktopMode': widget.desktopMode,
      'jsEnabled': widget.jsEnabled,
      'cookiesEnabled': widget.cookiesEnabled,
      'thirdPartyCookiesEnabled': widget.thirdPartyCookiesEnabled,
      'hardwareAccelerationEnabled': widget.hardwareAccelerationEnabled,
      'forceDarkMode': widget.forceDarkMode,
      'popupBlockingEnabled': widget.popupBlockingEnabled,
      'customUserAgent': widget.customUserAgent,
      'userAgentMode': widget.userAgentMode,
      'pinchToZoomEnabled': widget.pinchToZoomEnabled,
      'openLinksExternally': widget.openLinksExternally,
      'loadImagesEnabled': widget.loadImagesEnabled,
      'backgroundPlaybackEnabled': widget.backgroundPlaybackEnabled,
      'httpsOnlyEnabled': widget.httpsOnlyEnabled,
      'textZoom': widget.textZoom,
      'whitelistedHosts': widget.whitelistedHosts,
    };

    return Listener(
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      behavior: HitTestBehavior.translucent,
      child: PlatformViewLink(
        viewType: viewType,
        surfaceFactory: (context, controller) {
          return AndroidViewSurface(
            controller: controller as AndroidViewController,
            gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
            hitTestBehavior: PlatformViewHitTestBehavior.opaque,
          );
        },
        onCreatePlatformView: (params) {
          return PlatformViewsService.initSurfaceAndroidView(
            id: params.id,
            viewType: viewType,
            layoutDirection: TextDirection.ltr,
            creationParams: creationParams,
            creationParamsCodec: const StandardMessageCodec(),
            onFocus: () => params.onFocusChanged(true),
          )
            ..addOnPlatformViewCreatedListener((id) {
              params.onPlatformViewCreated(id);
              _onPlatformViewCreated(id);
            })
            ..create();
        },
      ),
    );
  }
}
