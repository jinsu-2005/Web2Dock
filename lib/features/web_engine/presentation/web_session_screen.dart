import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/color_utils.dart';
import '../../../core/widgets/app_icon_avatar.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../platform/shortcut_channel.dart';
import '../../../platform/storage_channel.dart';
import '../../../platform/system_channel.dart';
import '../../../platform/web_engine_channel.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/app_settings_provider.dart';
import '../../settings/presentation/handle_customizer_screen.dart';
import '../../settings/presentation/permissions_provider.dart';
import '../../website_app/domain/web_app.dart';
import '../../website_app/presentation/app_settings_sheet.dart';
import '../../website_app/presentation/web_app_provider.dart';
import '../../website_library/presentation/default_library_provider.dart';
import '../../website_onboarding/presentation/edit_website_screen.dart';
import 'blocked_requests_sheet.dart';
import 'web_engine_view.dart';
import 'widgets/floating_control_handle.dart';

/// Renders any installed WebApp (or catalog preview via `preview_<id>`) as a
/// standalone native-like app experience with a single mounted WebView instance.
class WebSessionScreen extends ConsumerStatefulWidget {
  final String appId;

  const WebSessionScreen({super.key, required this.appId});

  @override
  ConsumerState<WebSessionScreen> createState() => _WebSessionScreenState();
}

class _WebSessionScreenState extends ConsumerState<WebSessionScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _drawerCtrl;
  late final Animation<double> _drawerAnim;
  final _urlController = TextEditingController();
  final _findController = TextEditingController();

  bool _controlsVisible = false;
  bool _findBarVisible = false;
  int _findActiveMatch = 0;
  int _findTotalMatches = 0;

  String? _currentUrl;
  String? _pageTitle;
  int _progress = 0;
  bool _isLoading = true;
  bool _showSplash = true;
  int _blockedCount = 0;
  bool _isFullscreen = false;
  bool _isInPiP = false;
  bool _canGoBack = false;
  bool _canGoForward = false;
  int _crashRecoveryCount = 0;
  WebLoadError? _loadError;

  // Biometric gate
  bool _biometricUnlocked = false;
  bool _biometricAuthenticating = false;

  Timer? _refreshTimer;
  Timer? _splashSafeguardTimer;
  WebEngineChannel? _channel;

  bool get _isPreviewSession => widget.appId.startsWith('preview_');

  WebApp? _resolveApp() {
    if (widget.appId.startsWith('preview_schedule_')) {
      final catalogId = widget.appId.replaceFirst('preview_schedule_', '');
      final item = ref.read(catalogNotifierProvider.notifier).findById(catalogId);
      if (item == null || item.config.scheduleUrl == null) return null;
      return WebApp(
        id: widget.appId,
        url: item.config.scheduleUrl!,
        name: '${item.config.nameOverride ?? item.metadata.title} Schedule',
        faviconUrl: item.config.faviconOverride ?? item.metadata.faviconUrl,
        themeColorHex: item.metadata.themeColorHex,
        isIncognito: true,
        category: item.config.categoryId,
      );
    }
    if (_isPreviewSession) {
      final catalogId = widget.appId.replaceFirst('preview_', '');
      final item = ref.read(catalogNotifierProvider.notifier).findById(catalogId);
      if (item == null) return null;
      return WebApp(
        id: 'preview_$catalogId',
        url: item.metadata.resolvedUrl,
        name: item.config.nameOverride ?? item.metadata.title,
        faviconUrl: item.config.faviconOverride ?? item.metadata.faviconUrl,
        themeColorHex: item.metadata.themeColorHex,
        isIncognito: true,
        category: item.config.categoryId,
      );
    }
    return ref.read(webAppNotifierProvider.notifier).findById(widget.appId);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _drawerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _drawerAnim = CurvedAnimation(parent: _drawerCtrl, curve: Curves.easeOutCubic);

    SystemChannel.setPiPListener((inPiP) {
      if (mounted) {
        setState(() {
          _isInPiP = inPiP;
          if (inPiP) {
            _controlsVisible = false;
            _findBarVisible = false;
          }
        });
      }
    });

    // Safeguard: never leave splash screen stuck forever on slow or failing sites
    _splashSafeguardTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _showSplash) {
        setState(() => _showSplash = false);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final app = _resolveApp();
      if (app == null) return;
      _urlController.text = app.url;
      _updateTaskDescription(app);
      if (!_isPreviewSession) {
        ref.read(appSettingsProvider.notifier).setLastActiveAppId(app.id);
      }
      if (app.isBiometricLocked) {
        _triggerBiometricUnlock(app);
      } else {
        setState(() => _biometricUnlocked = true);
      }
      _startTimer();
    });
  }

  @override
  void dispose() {
    SystemChannel.setPiPListener(null);
    WidgetsBinding.instance.removeObserver(this);
    _stopTimer();
    _splashSafeguardTimer?.cancel();
    _resetTaskDescription();
    _drawerCtrl.dispose();
    _urlController.dispose();
    _findController.dispose();
    super.dispose();
  }

  Future<void> _triggerBiometricUnlock(WebApp app) async {
    if (_biometricAuthenticating) return;
    setState(() => _biometricAuthenticating = true);
    final ok = await SystemChannel.authenticateBiometric(
      title: 'Unlock ${app.effectiveDisplayName}',
      subtitle: 'Verify your identity to open this WebApp',
    );
    if (!mounted) return;
    setState(() {
      _biometricAuthenticating = false;
      _biometricUnlocked = ok;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startTimer();
      _channel?.resume();
    } else if (state == AppLifecycleState.paused) {
      _stopTimer();
      // Native Web2DockEngineView respects backgroundPlaybackEnabled & PiP automatically
      _channel?.pause();
    }
  }

  void _startTimer() {
    _stopTimer();
    final app = _resolveApp();
    if (app == null) return;
    final settings = ref.read(appSettingsProvider);
    final enabled = app.autoRefreshEnabledOverride ?? settings.autoRefreshEnabled;
    final interval = app.autoRefreshIntervalOverride ?? settings.autoRefreshInterval;

    if (enabled && interval >= 5) {
      _refreshTimer = Timer.periodic(Duration(seconds: interval), (_) {
        if (mounted && !_isLoading) {
          _channel?.reload();
        }
      });
    }
  }

  void _stopTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  void _updateTaskDescription(WebApp app) {
    SystemChannel.updateTaskDescription(
      label: app.effectiveDisplayName,
      themeColor: app.themeColorHex,
      faviconUrl: app.faviconUrl,
      customIconPath: app.customIconPath,
    );
  }

  void _resetTaskDescription() {
    SystemChannel.updateTaskDescription(
      label: 'Web2Dock',
      themeColor: '#6366F1',
    );
  }

  void _toggleControls() {
    if (_controlsVisible) {
      _hideControls();
    } else {
      setState(() => _controlsVisible = true);
      _drawerCtrl.forward();
    }
  }

  void _hideControls() {
    if (!_controlsVisible) return;
    _drawerCtrl.reverse().then((_) {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  void _openFindBar() {
    _hideControls();
    setState(() {
      _findBarVisible = true;
      _findActiveMatch = 0;
      _findTotalMatches = 0;
    });
  }

  void _closeFindBar() {
    _channel?.clearMatches();
    _findController.clear();
    setState(() {
      _findBarVisible = false;
      _findActiveMatch = 0;
      _findTotalMatches = 0;
    });
  }

  void _handleNotchLongPress(
    String action,
    WebApp app,
    AppSettings settings,
  ) {
    HapticFeedback.mediumImpact();
    switch (action) {
      case 'back':
        if (_canGoBack) {
          _channel?.goBack();
        } else {
          showAppToast(context, 'No previous page');
        }
      case 'reload':
        _channel?.reload();
      case 'pip':
        _enterVideoPiP();
      case 'shield':
        _toggleShield(app, settings);
      case 'home':
        if (Navigator.of(context).canPop()) {
          context.pop();
        } else {
          context.go('/');
        }
    }
  }

  Future<void> _enterVideoPiP() async {
    _hideControls();
    final channel = _channel;
    if (channel == null) return;
    final res = await channel.enterVideoPiP();
    if (!mounted) return;
    if (!res.entered && res.reason == 'no_video') {
      showAppToast(context, 'Play a video first to use Picture-in-Picture.');
    }
  }

  Future<void> _showOsPermissionBlockedDialog(
    String permissionLabel,
    String origin,
  ) async {
    if (!mounted) return;
    final host = Uri.tryParse(origin)?.host ?? origin;
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$permissionLabel Blocked'),
        content: Text(
          '${host.isNotEmpty ? host : 'This site'} needs $permissionLabel, '
          'but it is turned off in Android Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    if (open == true) {
      await SystemChannel.openAppSettings();
    }
  }

  /// Properly loads the entered URL or DuckDuckGo/Google search query inside the WebView.
  void _navigateTo(String rawInput) {
    var input = rawInput.trim();
    if (input.isEmpty) return;

    final looksLikeUrl = !input.contains(' ') &&
        (input.startsWith('http://') ||
            input.startsWith('https://') ||
            input.contains('.'));

    if (!looksLikeUrl) {
      input = 'https://duckduckgo.com/?q=${Uri.encodeComponent(input)}';
    } else if (!input.startsWith('http://') && !input.startsWith('https://')) {
      input = 'https://$input';
    }

    setState(() {
      _currentUrl = input;
      _urlController.text = input;
      _loadError = null;
      _isLoading = true;
    });
    _channel?.loadUrl(input);
    _hideControls();
    FocusScope.of(context).unfocus();
  }

  void _toggleShield(WebApp app, AppSettings settings) {
    if (_isPreviewSession) return;
    final currentEffective =
        settings.adBlockerEnabled && (app.shieldEnabledOverride ?? app.shieldEnabled);
    final updated = app.copyWith(shieldEnabledOverride: !currentEffective);
    ref.read(webAppNotifierProvider.notifier).updateApp(updated);
  }

  void _toggleDesktopMode(WebApp app, AppSettings settings) {
    if (_isPreviewSession) return;
    final currentEffective = app.desktopModeOverride ??
        (app.desktopMode || settings.defaultMode == AppDefaultMode.desktop);
    final updated = app.copyWith(desktopModeOverride: !currentEffective);
    ref.read(webAppNotifierProvider.notifier).updateApp(updated);
  }

  void _adjustTextZoom(WebApp app, AppSettings settings, int delta) {
    if (_isPreviewSession) return;
    final current = app.textZoomOverride ?? settings.defaultTextZoom;
    final next = (current + delta).clamp(70, 160);
    ref.read(webAppNotifierProvider.notifier).updateApp(
          app.copyWith(textZoomOverride: next),
        );
  }

  void _openBlockedLog(WebApp app, AppSettings settings) {
    final ch = _channel;
    if (ch == null) return;
    _hideControls();
    final effectiveShield =
        settings.adBlockerEnabled && (app.shieldEnabledOverride ?? app.shieldEnabled);
    final mergedWhitelist = {...settings.whitelistedHosts, ...app.whitelistedHosts}.toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlockedRequestsSheet(
        channel: ch,
        shieldEnabled: effectiveShield,
        whitelistedHosts: mergedWhitelist,
        onToggleShield: (enabled) {
          if (!_isPreviewSession) {
            ref.read(webAppNotifierProvider.notifier).updateApp(
                  app.copyWith(shieldEnabledOverride: enabled),
                );
          } else {
            ch.updateSettings(shieldEnabled: enabled);
          }
        },
        onWhitelistHost: (host) {
          if (!_isPreviewSession) {
            ref.read(webAppNotifierProvider.notifier).addAppWhitelistedHost(app.id, host);
          }
          ch.addWhitelistHost(host);
        },
        onRemoveWhitelistedHost: (host) {
          if (!_isPreviewSession) {
            ref.read(webAppNotifierProvider.notifier).removeAppWhitelistedHost(app.id, host);
          }
          ref.read(appSettingsProvider.notifier).removeWhitelistedHost(host);
          ch.removeWhitelistHost(host);
        },
      ),
    );
  }

  void _showAppSettings(BuildContext context, WebApp app) {
    if (_isPreviewSession) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => AppSettingsSheet(
        app: app,
        onUpdateApp: (updated) {
          ref.read(webAppNotifierProvider.notifier).updateApp(updated);
          if (updated.effectiveDisplayName != app.effectiveDisplayName) {
            _updateTaskDescription(updated);
          }
          _startTimer();
        },
        onPinShortcut: () async {
          Navigator.pop(ctx);
          final status = await ShortcutChannel.pinShortcut(
            appId: app.id,
            appName: app.effectiveDisplayName,
            themeColor: app.themeColorHex,
            faviconUrl: app.faviconUrl,
            customIconPath: app.customIconPath,
          );
          if (status == 'SUCCESS') {
            await ref.read(webAppNotifierProvider.notifier).markShortcutInstalled(app.id);
          }
          if (!context.mounted) return;
          showAppToast(
            context,
            status == 'SUCCESS'
                ? 'Pinned ${app.effectiveDisplayName} to home screen.'
                : 'Could not pin shortcut ($status).',
          );
        },
        onClearData: () async {
          Navigator.pop(ctx);
          final ok = await StorageChannel.clearProfileData(app.id);
          _channel?.reload();
          if (!context.mounted) return;
          showAppToast(
            context,
            ok
                ? 'Cleared data for ${app.effectiveDisplayName}.'
                : 'Could not clear browsing data.',
          );
        },
        onUninstall: () {
          Navigator.pop(ctx);
          _confirmUninstall(context, app);
        },
        onCustomize: () {
          Navigator.pop(ctx);
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => EditWebsiteScreen(app: app)),
          );
        },
      ),
    );
  }

  void _confirmUninstall(BuildContext context, WebApp app) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Uninstall App'),
        content: Text(
          'Remove "${app.effectiveDisplayName}" from Web2Dock? '
          'Its isolated WebKit profile, cookies, and shortcut will be cleared.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(webAppNotifierProvider.notifier).removeApp(app.id);
              if (context.mounted) context.go('/');
            },
            child: const Text('Uninstall'),
          ),
        ],
      ),
    );
  }

  Future<bool> _showPermissionDialog(String origin, String resource) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$resource Permission'),
        content: Text('"$origin" is requesting access to your $resource.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Deny'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Allow'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// Unified back-navigation priority:
  /// 1. Exit Fullscreen Video -> 2. Close Find Bar -> 3. Close Control Drawer
  /// -> 4. WebView Back -> 5. Return to Library / System Exit
  Future<void> _handleBackPress() async {
    if (_isFullscreen) {
      await _channel?.exitFullscreen();
      return;
    }
    if (_findBarVisible) {
      _closeFindBar();
      return;
    }
    if (_controlsVisible) {
      _hideControls();
      return;
    }
    if (_canGoBack && _channel != null) {
      final wentBack = await _channel!.goBack();
      if (wentBack) return;
      if (mounted) setState(() => _canGoBack = false);
    }
    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final libraryState = ref.watch(webAppNotifierProvider);
    final scheme = Theme.of(context).colorScheme;

    WebApp? app;
    if (_isPreviewSession) {
      app = _resolveApp();
    } else {
      for (final a in libraryState.apps) {
        if (a.id == widget.appId) {
          app = a;
          break;
        }
      }
    }

    if (app == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Web2Dock')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.web_asset_off_rounded, size: 56, color: scheme.onSurfaceVariant),
              const SizedBox(height: 12),
              const Text('This WebApp is no longer installed.'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.go('/'),
                child: const Text('Go to Library'),
              ),
            ],
          ),
        ),
      );
    }

    final currentApp = app;
    final themeColor = parseHexColor(currentApp.themeColorHex);
    final sessionUrl = _currentUrl ?? currentApp.url;

    // Effective settings (global + per-app overrides)
    final effectiveShield = settings.adBlockerEnabled &&
        (currentApp.shieldEnabledOverride ?? currentApp.shieldEnabled);
    final effectiveDesktop = currentApp.desktopModeOverride ??
        (currentApp.desktopMode || settings.defaultMode == AppDefaultMode.desktop);
    final effectiveJs = currentApp.jsEnabledOverride ?? settings.javascriptEnabled;
    final effectiveCookies = currentApp.cookiesEnabledOverride ?? settings.cookiesEnabled;
    final effective3pCookies =
        currentApp.thirdPartyCookiesEnabledOverride ?? settings.thirdPartyCookiesEnabled;
    final effectiveZoom = currentApp.pinchToZoomEnabledOverride ?? settings.pinchToZoomEnabled;
    final effectiveExternal =
        currentApp.openLinksExternallyOverride ?? settings.openLinksExternally;
    final effectiveImages = currentApp.loadImagesEnabledOverride ?? settings.loadImagesEnabled;
    final effectiveHttpsOnly = currentApp.httpsOnlyOverride ?? settings.httpsOnlyEnabled;
    final effectiveTextZoom = currentApp.textZoomOverride ?? settings.defaultTextZoom;
    final effectiveCustomUa = currentApp.customUserAgent.isNotEmpty
        ? currentApp.customUserAgent
        : (settings.userAgentMode == UserAgentMode.custom ? settings.customUserAgent : '');
    final mergedWhitelist = <String>{
      ...settings.whitelistedHosts,
      ...currentApp.whitelistedHosts,
    }.toList();

    final isShortcutMode = !Navigator.of(context).canPop();
    final shouldInterceptPop = _isFullscreen || _findBarVisible || _controlsVisible || _canGoBack;
    final dockBottom = settings.notchAnchor == 'bottom' ||
        (settings.notchAnchor == 'free' && settings.notchPosY > 0.72);

    // Biometric lock gate
    if (currentApp.isBiometricLocked && !_biometricUnlocked) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIconAvatar(
                  faviconUrl: currentApp.faviconUrl,
                  customIconPath: currentApp.customIconPath,
                  themeColor: themeColor,
                  size: 76,
                  borderRadius: 20,
                  fallbackLabel: currentApp.effectiveDisplayName,
                ),
                const SizedBox(height: 16),
                Text(
                  '${currentApp.effectiveDisplayName} is Locked',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Authenticate with biometrics or device PIN to open this app.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _biometricAuthenticating
                      ? null
                      : () => _triggerBiometricUnlock(currentApp),
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: const Text('Unlock'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).canPop() ? context.pop() : context.go('/'),
                  child: const Text('Back to Library'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: !shouldInterceptPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackPress();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          top: !_isFullscreen && !_isInPiP,
          bottom: !_isFullscreen && !_isInPiP,
          child: Stack(
            children: [
              // Single mounted WebEngineView — never destroyed on fullscreen or setting changes!
              Positioned.fill(
                child: WebEngineView(
                  key: ValueKey('${currentApp.id}_${settings.hardwareAccelerationEnabled}_$_crashRecoveryCount'),
                  initialUrl: currentApp.url,
                  profileId: currentApp.id,
                  isIncognito: currentApp.isIncognito,
                  shieldEnabled: effectiveShield,
                  desktopMode: effectiveDesktop,
                  jsEnabled: effectiveJs,
                  cookiesEnabled: effectiveCookies,
                  thirdPartyCookiesEnabled: effective3pCookies,
                  hardwareAccelerationEnabled: settings.hardwareAccelerationEnabled,
                  forceDarkMode: settings.forceDarkModeForWebsites,
                  popupBlockingEnabled: settings.popupBlockingEnabled,
                  customUserAgent: effectiveCustomUa,
                  userAgentMode: settings.userAgentMode.name,
                  pinchToZoomEnabled: effectiveZoom,
                  openLinksExternally: effectiveExternal,
                  loadImagesEnabled: effectiveImages,
                  twoFingerReloadEnabled: settings.twoFingerReloadEnabled,
                  backgroundPlaybackEnabled: settings.backgroundPlaybackEnabled,
                  httpsOnlyEnabled: effectiveHttpsOnly,
                  textZoom: effectiveTextZoom,
                  whitelistedHosts: mergedWhitelist,
                  onChannelCreated: (ch) => _channel = ch,
                  onProgressChanged: (progress) {
                    if (!mounted) return;
                    setState(() {
                      _progress = progress;
                      if (progress >= 85 && _showSplash) _showSplash = false;
                      if (progress >= 100) _isLoading = false;
                    });
                  },
                  onTitleChanged: (title) {
                    if (mounted) setState(() => _pageTitle = title);
                  },
                  onPageStarted: (url) {
                    if (!mounted) return;
                    setState(() {
                      _currentUrl = url;
                      _urlController.text = url;
                      _isLoading = true;
                      _loadError = null;
                    });
                  },
                  onPageFinished: (url) {
                    if (!mounted) return;
                    setState(() {
                      _currentUrl = url;
                      _urlController.text = url;
                      _isLoading = false;
                      _showSplash = false;
                    });
                    _startTimer();
                  },
                  onResourceBlocked: (count) {
                    if (mounted) setState(() => _blockedCount = count);
                  },
                  onBlockedRedirect: (url, host, reason) {
                    if (!mounted || host.isEmpty) return;
                    showAppToast(
                      context,
                      'Blocked redirect to $host',
                      actionLabel: 'Allow',
                      onAction: () {
                        if (!_isPreviewSession) {
                          ref
                              .read(webAppNotifierProvider.notifier)
                              .addAppWhitelistedHost(currentApp.id, host);
                        }
                        _channel?.addWhitelistHost(host);
                        _channel?.loadUrl(url);
                      },
                    );
                  },
                  onLoadError: (err) {
                    if (!mounted) return;
                    setState(() {
                      _loadError = err;
                      _isLoading = false;
                      _showSplash = false;
                    });
                  },
                  onFindResult: (active, total) {
                    if (mounted) {
                      setState(() {
                        _findActiveMatch = active;
                        _findTotalMatches = total;
                      });
                    }
                  },
                  onEnterFullscreen: () {
                    if (!mounted) return;
                    setState(() {
                      _isFullscreen = true;
                      _controlsVisible = false;
                      _findBarVisible = false;
                    });
                  },
                  onExitFullscreen: () {
                    if (!mounted) return;
                    setState(() => _isFullscreen = false);
                    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
                  },
                  onHistoryChanged: (canBack, canFwd) {
                    if (mounted && (_canGoBack != canBack || _canGoForward != canFwd)) {
                      setState(() {
                        _canGoBack = canBack;
                        _canGoForward = canFwd;
                      });
                    }
                  },
                  onRenderProcessCrash: () {
                    if (!mounted) return;
                    setState(() {
                      _crashRecoveryCount++;
                      _isLoading = true;
                    });
                  },
                  onPermissionRequest: (origin, resources) async {
                    final perms = ref.read(permissionsProvider.notifier);
                    final requested = <String>[];
                    if (resources.contains('android.webkit.resource.VIDEO_CAPTURE')) {
                      requested.add(WebPermissionResources.camera);
                    }
                    if (resources.contains('android.webkit.resource.AUDIO_CAPTURE')) {
                      requested.add(WebPermissionResources.microphone);
                    }
                    if (resources.contains('android.webkit.resource.PROTECTED_MEDIA_ID')) {
                      requested.add(WebPermissionResources.protectedMedia);
                    }
                    if (requested.isEmpty) return false;

                    // If every requested resource is explicitly denied, block immediately
                    final states = {for (final r in requested) r: perms.getPermission(origin, r)};
                    if (states.values.every((s) => s == PermissionState.denied)) {
                      return false;
                    }
                    if (states.values.every((s) => s == PermissionState.granted)) {
                      return true;
                    }

                    final toPrompt = requested
                        .where((r) => states[r] == PermissionState.prompt)
                        .toList();
                    if (toPrompt.isEmpty) {
                      return states.values.any((s) => s == PermissionState.granted);
                    }

                    final label = toPrompt.join(' & ');
                    final granted = await _showPermissionDialog(origin, label);
                    for (final r in toPrompt) {
                      await perms.setSitePermission(
                        origin,
                        r,
                        granted ? PermissionState.granted : PermissionState.denied,
                      );
                    }
                    return granted;
                  },
                  onPermissionBlockedInOs: (permissionLabel, origin) {
                    _showOsPermissionBlockedDialog(permissionLabel, origin);
                  },
                  onGeolocationPermission: (origin) async {
                    final perms = ref.read(permissionsProvider.notifier);
                    final state = perms.getPermission(origin, WebPermissionResources.location);
                    if (state == PermissionState.granted) return true;
                    if (state == PermissionState.denied) return false;
                    final granted =
                        await _showPermissionDialog(origin, WebPermissionResources.location);
                    await perms.setSitePermission(
                      origin,
                      WebPermissionResources.location,
                      granted ? PermissionState.granted : PermissionState.denied,
                    );
                    return granted;
                  },
                ),
              ),

              // Thin top loading progress bar
              if (_isLoading && !_showSplash && !_isFullscreen && !_isInPiP)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    value: _progress > 0 && _progress < 100 ? _progress / 100.0 : null,
                    minHeight: 3,
                    color: themeColor,
                    backgroundColor: Colors.transparent,
                  ),
                ),

              // Clean retryable Error / SSL Error overlay
              if (_loadError != null && !_isFullscreen && !_isInPiP)
                Positioned.fill(
                  child: _SessionErrorOverlay(
                    error: _loadError!,
                    httpsOnlyEnabled: effectiveHttpsOnly,
                    onRetry: () {
                      setState(() {
                        _loadError = null;
                        _isLoading = true;
                      });
                      _channel?.reload();
                    },
                    onAllowHttpOnce: _loadError!.url.startsWith('https://')
                        ? () {
                            final httpUrl = _loadError!.url.replaceFirst('https://', 'http://');
                            final host = _loadError!.host.isNotEmpty
                                ? _loadError!.host
                                : (Uri.tryParse(httpUrl)?.host ?? '');
                            setState(() {
                              _loadError = null;
                              _isLoading = true;
                            });
                            _channel?.allowHttpHost(host, httpUrl);
                          }
                        : null,
                    onOpenExternal: () => _channel?.openExternalBrowser(_loadError!.url),
                    onGoHome: () => context.go('/'),
                  ),
                ),

              // Find-in-page bar
              if (_findBarVisible && !_isFullscreen && !_isInPiP)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Material(
                    color: scheme.surfaceContainerHigh,
                    elevation: 6,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _findController,
                              autofocus: true,
                              decoration: const InputDecoration(
                                hintText: 'Find in page…',
                                border: InputBorder.none,
                                isDense: true,
                              ),
                              onChanged: (q) => _channel?.findInPage(q),
                              onSubmitted: (_) => _channel?.findNext(forward: true),
                            ),
                          ),
                          if (_findController.text.isNotEmpty)
                            Text(
                              _findTotalMatches > 0
                                  ? '${_findActiveMatch + 1}/$_findTotalMatches'
                                  : '0/0',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          IconButton(
                            tooltip: 'Previous match',
                            icon: const Icon(Icons.keyboard_arrow_up_rounded),
                            onPressed: () => _channel?.findNext(forward: false),
                          ),
                          IconButton(
                            tooltip: 'Next match',
                            icon: const Icon(Icons.keyboard_arrow_down_rounded),
                            onPressed: () => _channel?.findNext(forward: true),
                          ),
                          IconButton(
                            tooltip: 'Close find',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: _closeFindBar,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Customizable Floating / Edge-Docked Control Handle
              if (!_isFullscreen && !_controlsVisible && !_findBarVisible && !_isInPiP && !settings.hideNotch)
                Positioned.fill(
                  child: FloatingControlHandle(
                    settings: settings,
                    siteThemeColor: themeColor,
                    faviconUrl: currentApp.faviconUrl,
                    customIconPath: currentApp.customIconPath,
                    fallbackLabel: currentApp.effectiveDisplayName,
                    blockedCount: _blockedCount,
                    shieldEnabled: effectiveShield,
                    onTap: _toggleControls,
                    onLongPress: settings.notchLongPressAction == 'none'
                        ? null
                        : () => _handleNotchLongPress(
                              settings.notchLongPressAction,
                              currentApp,
                              settings,
                            ),
                    onPositionChanged: (anchor, posX, posY) {
                      ref.read(appSettingsProvider.notifier).updateSettings(
                            settings.copyWith(
                              notchAnchor: anchor,
                              notchPosX: posX,
                              notchPosY: posY,
                            ),
                          );
                    },
                  ),
                ),

              // Tap outside to dismiss drawer
              if (_controlsVisible && !_isFullscreen)
                Positioned.fill(
                  child: GestureDetector(
                    onTap: _hideControls,
                    behavior: HitTestBehavior.translucent,
                    child: Container(color: Colors.black38),
                  ),
                ),

              // Slide-down / Slide-up Control Drawer
              if (_controlsVisible && !_isFullscreen)
                Positioned(
                  top: dockBottom ? null : 0,
                  bottom: dockBottom ? 0 : null,
                  left: 0,
                  right: 0,
                  child: SizeTransition(
                    sizeFactor: _drawerAnim,
                    axisAlignment: dockBottom ? 1 : -1,
                    child: _ControlDrawer(
                      app: currentApp,
                      pageTitle: _pageTitle,
                      themeColor: themeColor,
                      urlController: _urlController,
                      currentUrl: sessionUrl,
                      blockedCount: _blockedCount,
                      shieldEnabled: effectiveShield,
                      desktopMode: effectiveDesktop,
                      textZoom: effectiveTextZoom,
                      canGoBack: _canGoBack,
                      canGoForward: _canGoForward,
                      isLoading: _isLoading,
                      isPreview: _isPreviewSession,
                      showBackToLibrary: !isShortcutMode,
                      dockedAtBottom: dockBottom,
                      drawerColorHex: settings.drawerColorHex,
                      onNavigate: _navigateTo,
                      onBackToLibrary: () =>
                          Navigator.of(context).canPop() ? context.pop() : context.go('/'),
                      onWebBack: () => _channel?.goBack(),
                      onWebForward: () => _channel?.goForward(),
                      onReloadOrStop: () {
                        if (_isLoading) {
                          _channel?.stopLoading();
                        } else {
                          _channel?.reload();
                        }
                      },
                      onGoHomeUrl: () => _navigateTo(currentApp.url),
                      onFindInPage: _openFindBar,
                      onPip: _enterVideoPiP,
                      onOpenShieldLog: () => _openBlockedLog(currentApp, settings),
                      onToggleShield: () => _toggleShield(currentApp, settings),
                      onToggleDesktopMode: () => _toggleDesktopMode(currentApp, settings),
                      onAdjustTextZoom: (delta) => _adjustTextZoom(currentApp, settings, delta),
                      onShare: () {
                        _hideControls();
                        SharePlus.instance.share(
                          ShareParams(uri: Uri.tryParse(sessionUrl), text: sessionUrl, subject: currentApp.effectiveDisplayName),
                        );
                      },
                      onOpenExternal: () {
                        _hideControls();
                        _channel?.openExternalBrowser(sessionUrl);
                      },
                      onShowSettings: () {
                        _hideControls();
                        _showAppSettings(context, currentApp);
                      },
                      onCustomizeHandle: () {
                        _hideControls();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const HandleCustomizerScreen(),
                          ),
                        );
                      },
                      onClose: _hideControls,
                    ),
                  ),
                ),

              // Initial Splash Overlay (auto-dismissed on load or 4s timeout)
              if (_showSplash)
                Positioned.fill(
                  child: Container(
                    color: scheme.surface,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Spacer(),
                        AppIconAvatar(
                          faviconUrl: currentApp.faviconUrl,
                          customIconPath: currentApp.customIconPath,
                          themeColor: themeColor,
                          size: 92,
                          borderRadius: 24,
                          fallbackLabel: currentApp.effectiveDisplayName,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(height: 18),
                        Text(
                          currentApp.effectiveDisplayName,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        if (currentApp.isIncognito) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Incognito Session',
                            style: TextStyle(color: scheme.primary, fontSize: 12),
                          ),
                        ],
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 48),
                          child: SizedBox(
                            width: 64,
                            child: LinearProgressIndicator(
                              minHeight: 3,
                              color: themeColor,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SessionErrorOverlay extends StatelessWidget {
  final WebLoadError error;
  final bool httpsOnlyEnabled;
  final VoidCallback onRetry;
  final VoidCallback? onAllowHttpOnce;
  final VoidCallback onOpenExternal;
  final VoidCallback onGoHome;

  const _SessionErrorOverlay({
    required this.error,
    required this.httpsOnlyEnabled,
    required this.onRetry,
    this.onAllowHttpOnce,
    required this.onOpenExternal,
    required this.onGoHome,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surface,
      padding: const EdgeInsets.all(28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                error.isSsl ? Icons.gpp_bad_rounded : Icons.wifi_off_rounded,
                size: 56,
                color: error.isSsl ? scheme.error : scheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                error.isSsl ? 'Connection Not Secure' : 'Unable to Load Page',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                error.description,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              Text(
                error.url,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry'),
                  ),
                  if (httpsOnlyEnabled && onAllowHttpOnce != null)
                    OutlinedButton.icon(
                      onPressed: onAllowHttpOnce,
                      icon: const Icon(Icons.lock_open_rounded),
                      label: const Text('Try HTTP'),
                    ),
                  OutlinedButton.icon(
                    onPressed: onOpenExternal,
                    icon: const Icon(Icons.open_in_browser_rounded),
                    label: const Text('Open in Browser'),
                  ),
                  TextButton(
                    onPressed: onGoHome,
                    child: const Text('Back to Library'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ControlDrawer extends StatelessWidget {
  final WebApp app;
  final String? pageTitle;
  final Color themeColor;
  final TextEditingController urlController;
  final String currentUrl;
  final int blockedCount;
  final bool shieldEnabled;
  final bool desktopMode;
  final int textZoom;
  final bool canGoBack;
  final bool canGoForward;
  final bool isLoading;
  final bool isPreview;
  final bool showBackToLibrary;
  final bool dockedAtBottom;
  final String drawerColorHex;
  final ValueChanged<String> onNavigate;
  final VoidCallback onBackToLibrary;
  final VoidCallback onWebBack;
  final VoidCallback onWebForward;
  final VoidCallback onReloadOrStop;
  final VoidCallback onGoHomeUrl;
  final VoidCallback onFindInPage;
  final VoidCallback onPip;
  final VoidCallback onOpenShieldLog;
  final VoidCallback onToggleShield;
  final VoidCallback onToggleDesktopMode;
  final ValueChanged<int> onAdjustTextZoom;
  final VoidCallback onShare;
  final VoidCallback onOpenExternal;
  final VoidCallback onShowSettings;
  final VoidCallback onCustomizeHandle;
  final VoidCallback onClose;

  const _ControlDrawer({
    required this.app,
    required this.pageTitle,
    required this.themeColor,
    required this.urlController,
    required this.currentUrl,
    required this.blockedCount,
    required this.shieldEnabled,
    required this.desktopMode,
    required this.textZoom,
    required this.canGoBack,
    required this.canGoForward,
    required this.isLoading,
    required this.isPreview,
    required this.showBackToLibrary,
    this.dockedAtBottom = false,
    this.drawerColorHex = '',
    required this.onNavigate,
    required this.onBackToLibrary,
    required this.onWebBack,
    required this.onWebForward,
    required this.onReloadOrStop,
    required this.onGoHomeUrl,
    required this.onFindInPage,
    required this.onPip,
    required this.onOpenShieldLog,
    required this.onToggleShield,
    required this.onToggleDesktopMode,
    required this.onAdjustTextZoom,
    required this.onShare,
    required this.onOpenExternal,
    required this.onShowSettings,
    required this.onCustomizeHandle,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final isSecure = currentUrl.startsWith('https://');
    final isCustomSurface = drawerColorHex.isNotEmpty;
    final bgColor = HandleStyleLabels.resolveDrawerBackground(
      drawerColorHex: drawerColorHex,
      scheme: scheme,
      siteThemeColor: themeColor,
      brightness: brightness,
    );
    final isBgLight = bgColor.computeLuminance() > 0.45;
    final fgColor = isCustomSurface
        ? (isBgLight ? const Color(0xFF0F172A) : Colors.white)
        : scheme.onSurface;
    final mutedColor = isCustomSurface
        ? fgColor.withValues(alpha: 0.72)
        : scheme.onSurfaceVariant;
    final inputBg = isCustomSurface
        ? fgColor.withValues(alpha: isBgLight ? 0.08 : 0.10)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.65);
    final borderColor = isCustomSurface
        ? fgColor.withValues(alpha: 0.16)
        : scheme.outlineVariant.withValues(alpha: 0.5);
    final drawerRadius = dockedAtBottom
        ? const BorderRadius.vertical(top: Radius.circular(22))
        : const BorderRadius.vertical(bottom: Radius.circular(22));

    return Material(
      color: bgColor,
      elevation: 12,
      borderRadius: drawerRadius,
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: drawerRadius,
          border: isCustomSurface
              ? Border.all(color: fgColor.withValues(alpha: 0.12))
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header row
              Row(
                children: [
                  if (showBackToLibrary)
                    IconButton(
                      tooltip: 'Back to Library',
                      icon: Icon(Icons.apps_rounded, color: fgColor),
                      onPressed: onBackToLibrary,
                    ),
                  AppIconAvatar(
                    faviconUrl: app.faviconUrl,
                    customIconPath: app.customIconPath,
                    siteUrl: app.url,
                    themeColor: themeColor,
                    size: 30,
                    borderRadius: 8,
                    fallbackLabel: app.effectiveDisplayName,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.effectiveDisplayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: fgColor,
                          ),
                        ),
                        if (pageTitle != null && pageTitle!.isNotEmpty)
                          Text(
                            pageTitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: mutedColor),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Customize handle & panel',
                    icon: Icon(Icons.palette_outlined, size: 20, color: fgColor),
                    onPressed: onCustomizeHandle,
                  ),
                  IconButton(
                    tooltip: 'Close toolbar',
                    icon: Icon(
                      dockedAtBottom
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.keyboard_arrow_up_rounded,
                      color: fgColor,
                    ),
                    onPressed: onClose,
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // URL / Search Bar + Browser Nav Row
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: inputBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 10),
                    Icon(
                      isSecure ? Icons.lock_rounded : Icons.lock_open_rounded,
                      size: 16,
                      color: isSecure ? Colors.greenAccent.shade400 : Colors.orangeAccent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: urlController,
                        style: TextStyle(fontSize: 13, color: fgColor),
                        cursorColor: fgColor,
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: 'Enter URL or search…',
                          hintStyle: TextStyle(color: mutedColor),
                        ),
                        textInputAction: TextInputAction.go,
                        keyboardType: TextInputType.url,
                        onTap: () => urlController.selection = TextSelection(
                          baseOffset: 0,
                          extentOffset: urlController.text.length,
                        ),
                        onSubmitted: onNavigate,
                      ),
                    ),
                    IconButton(
                      tooltip: isLoading ? 'Stop' : 'Reload',
                      icon: Icon(
                        isLoading ? Icons.close_rounded : Icons.refresh_rounded,
                        size: 18,
                        color: fgColor,
                      ),
                      onPressed: onReloadOrStop,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Primary Navigation Row (Back / Forward / Home / Find / External)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ToolbarAction(
                    icon: Icons.arrow_back_rounded,
                    label: 'Back',
                    enabled: canGoBack,
                    defaultColor: mutedColor,
                    onTap: onWebBack,
                  ),
                  _ToolbarAction(
                    icon: Icons.arrow_forward_rounded,
                    label: 'Forward',
                    enabled: canGoForward,
                    defaultColor: mutedColor,
                    onTap: onWebForward,
                  ),
                  _ToolbarAction(
                    icon: Icons.home_outlined,
                    label: 'Home',
                    defaultColor: mutedColor,
                    onTap: onGoHomeUrl,
                  ),
                  _ToolbarAction(
                    icon: Icons.find_in_page_outlined,
                    label: 'Find',
                    defaultColor: mutedColor,
                    onTap: onFindInPage,
                  ),
                  _ToolbarAction(
                    icon: Icons.open_in_browser_rounded,
                    label: 'Browser',
                    defaultColor: mutedColor,
                    onTap: onOpenExternal,
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Feature Actions Row (Shield / Desktop / PiP / Share / Settings)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ToolbarAction(
                    icon: shieldEnabled ? Icons.shield_rounded : Icons.shield_outlined,
                    label: shieldEnabled ? 'Shield ($blockedCount)' : 'Shield Off',
                    color: shieldEnabled ? Colors.greenAccent.shade400 : null,
                    defaultColor: mutedColor,
                    onTap: onOpenShieldLog,
                    onLongPress: onToggleShield,
                  ),
                  _ToolbarAction(
                    icon: desktopMode ? Icons.desktop_windows_rounded : Icons.smartphone_rounded,
                    label: desktopMode ? 'Desktop' : 'Mobile',
                    color: desktopMode ? scheme.primary : null,
                    defaultColor: mutedColor,
                    onTap: onToggleDesktopMode,
                  ),
                  _ToolbarAction(
                    icon: Icons.picture_in_picture_alt_rounded,
                    label: 'PiP',
                    defaultColor: mutedColor,
                    onTap: onPip,
                  ),
                  _ToolbarAction(
                    icon: Icons.share_rounded,
                    label: 'Share',
                    defaultColor: mutedColor,
                    onTap: onShare,
                  ),
                  if (!isPreview)
                    _ToolbarAction(
                      icon: Icons.tune_rounded,
                      label: 'Settings',
                      defaultColor: mutedColor,
                      onTap: onShowSettings,
                    ),
                ],
              ),

              // Quick Text Zoom Row
              if (!isPreview) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Text Size:', style: TextStyle(fontSize: 12, color: mutedColor)),
                    IconButton(
                      icon: Icon(
                        Icons.remove_circle_outline,
                        size: 20,
                        color: textZoom > 70 ? fgColor : fgColor.withValues(alpha: 0.25),
                      ),
                      onPressed: textZoom > 70 ? () => onAdjustTextZoom(-10) : null,
                    ),
                    Text(
                      '$textZoom%',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: fgColor,
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.add_circle_outline,
                        size: 20,
                        color: textZoom < 160 ? fgColor : fgColor.withValues(alpha: 0.25),
                      ),
                      onPressed: textZoom < 160 ? () => onAdjustTextZoom(10) : null,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final Color? defaultColor;
  final bool enabled;

  const _ToolbarAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.color,
    this.defaultColor,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final baseColor = defaultColor ?? scheme.onSurfaceVariant;
    final effectiveColor = !enabled
        ? baseColor.withValues(alpha: 0.30)
        : (color ?? baseColor);

    return InkWell(
      onTap: enabled ? onTap : null,
      onLongPress: enabled ? onLongPress : null,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 60,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: effectiveColor, size: 22),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, color: effectiveColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
