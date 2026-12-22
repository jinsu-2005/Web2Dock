import 'package:flutter/material.dart';
import '../../website_library/domain/library_models.dart';

/// Global application settings for Web2Dock.
/// Every single field here is wired to a live runtime behavior — zero phantom toggles.
class AppSettings {
  // ── Appearance ─────────────────────────────────────────────────────────────
  final ThemeMode themeMode;
  final bool forceDarkModeForWebsites;
  final AppDefaultMode defaultMode;
  final int defaultTextZoom;

  // ── Gestures & Navigation Handle ───────────────────────────────────────────
  final bool twoFingerReloadEnabled;
  final bool hideNotch;
  final double notchTransparency;
  final String notchAppearance;
  final String notchEffect;
  final String notchColorMode;
  final String notchCustomColorHex;
  final String drawerColorHex;
  final String notchIconStyle;
  final String notchSize;
  final String notchAnchor;
  final double notchPosX;
  final double notchPosY;
  final bool notchDraggable;
  final bool notchSnapToEdge;
  final bool notchAutoFade;
  final String notchLongPressAction;

  // ── Privacy & Security ─────────────────────────────────────────────────────
  final bool javascriptEnabled;
  final bool cookiesEnabled;
  final bool thirdPartyCookiesEnabled;
  final bool popupBlockingEnabled;
  final bool trackerBlockingEnabled;
  final bool httpsOnlyEnabled;

  // ── Performance & Media ────────────────────────────────────────────────────
  final bool hardwareAccelerationEnabled;
  final bool backgroundPlaybackEnabled;

  // ── Shield / Ad Blocking ───────────────────────────────────────────────────
  final bool adBlockerEnabled;
  final DateTime? filterListsLastUpdated;
  final List<String> enabledFilterLists;
  final List<String> disabledFilterLists;
  final List<Map<String, dynamic>> customFilterLists;
  final List<String> whitelistedHosts;

  // ── Network & Web Defaults ─────────────────────────────────────────────────
  final UserAgentMode userAgentMode;
  final String customUserAgent;
  final bool pinchToZoomEnabled;
  final bool openLinksExternally;
  final bool loadImagesEnabled;
  final bool autoRefreshEnabled;
  final int autoRefreshInterval;

  // ── Session, Updates & Custom Catalog Feeds ────────────────────────────────
  final bool restorePreviousSession;
  final String lastActiveAppId;
  final List<String> customCatalogUrls;
  final List<CatalogFeedSource> catalogSources;
  final bool showBuiltInCatalog;
  final bool autoCheckUpdates;
  final DateTime? lastUpdateCheckAt;

  const AppSettings({
    this.themeMode = ThemeMode.dark,
    this.forceDarkModeForWebsites = false,
    this.defaultMode = AppDefaultMode.mobile,
    this.defaultTextZoom = 100,
    this.twoFingerReloadEnabled = false,
    this.hideNotch = false,
    this.notchTransparency = 0.72,
    this.notchAppearance = 'pill',
    this.notchEffect = 'glass',
    this.notchColorMode = 'theme',
    this.notchCustomColorHex = '#0A1628',
    this.drawerColorHex = '',
    this.notchIconStyle = 'chevron',
    this.notchSize = 'medium',
    this.notchAnchor = 'top',
    this.notchPosX = 0.5,
    this.notchPosY = 0.0,
    this.notchDraggable = true,
    this.notchSnapToEdge = true,
    this.notchAutoFade = false,
    this.notchLongPressAction = 'back',
    this.javascriptEnabled = true,
    this.cookiesEnabled = true,
    this.thirdPartyCookiesEnabled = true,
    this.popupBlockingEnabled = true,
    this.trackerBlockingEnabled = true,
    this.httpsOnlyEnabled = true,
    this.hardwareAccelerationEnabled = true,
    this.backgroundPlaybackEnabled = false,
    this.adBlockerEnabled = true,
    this.filterListsLastUpdated,
    this.enabledFilterLists = const [],
    this.disabledFilterLists = const [],
    this.customFilterLists = const [],
    this.whitelistedHosts = const [],
    this.userAgentMode = UserAgentMode.defaultAgent,
    this.customUserAgent = '',
    this.pinchToZoomEnabled = true,
    this.openLinksExternally = false,
    this.loadImagesEnabled = true,
    this.autoRefreshEnabled = false,
    this.autoRefreshInterval = 30,
    this.restorePreviousSession = false,
    this.lastActiveAppId = '',
    this.customCatalogUrls = const [],
    this.catalogSources = const [],
    this.showBuiltInCatalog = true,
    this.autoCheckUpdates = true,
    this.lastUpdateCheckAt,
  });

  AppSettings copyWith({
    ThemeMode? themeMode,
    bool? forceDarkModeForWebsites,
    AppDefaultMode? defaultMode,
    int? defaultTextZoom,
    bool? twoFingerReloadEnabled,
    bool? hideNotch,
    double? notchTransparency,
    String? notchAppearance,
    String? notchEffect,
    String? notchColorMode,
    String? notchCustomColorHex,
    String? drawerColorHex,
    String? notchIconStyle,
    String? notchSize,
    String? notchAnchor,
    double? notchPosX,
    double? notchPosY,
    bool? notchDraggable,
    bool? notchSnapToEdge,
    bool? notchAutoFade,
    String? notchLongPressAction,
    bool? javascriptEnabled,
    bool? cookiesEnabled,
    bool? thirdPartyCookiesEnabled,
    bool? popupBlockingEnabled,
    bool? trackerBlockingEnabled,
    bool? httpsOnlyEnabled,
    bool? hardwareAccelerationEnabled,
    bool? backgroundPlaybackEnabled,
    bool? adBlockerEnabled,
    DateTime? filterListsLastUpdated,
    List<String>? enabledFilterLists,
    List<String>? disabledFilterLists,
    List<Map<String, dynamic>>? customFilterLists,
    List<String>? whitelistedHosts,
    UserAgentMode? userAgentMode,
    String? customUserAgent,
    bool? pinchToZoomEnabled,
    bool? openLinksExternally,
    bool? loadImagesEnabled,
    bool? autoRefreshEnabled,
    int? autoRefreshInterval,
    bool? restorePreviousSession,
    String? lastActiveAppId,
    List<String>? customCatalogUrls,
    List<CatalogFeedSource>? catalogSources,
    bool? showBuiltInCatalog,
    bool? autoCheckUpdates,
    DateTime? lastUpdateCheckAt,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      forceDarkModeForWebsites:
          forceDarkModeForWebsites ?? this.forceDarkModeForWebsites,
      defaultMode: defaultMode ?? this.defaultMode,
      defaultTextZoom: defaultTextZoom ?? this.defaultTextZoom,
      twoFingerReloadEnabled:
          twoFingerReloadEnabled ?? this.twoFingerReloadEnabled,
      hideNotch: hideNotch ?? this.hideNotch,
      notchTransparency: notchTransparency ?? this.notchTransparency,
      notchAppearance: notchAppearance ?? this.notchAppearance,
      notchEffect: notchEffect ?? this.notchEffect,
      notchColorMode: notchColorMode ?? this.notchColorMode,
      notchCustomColorHex: notchCustomColorHex ?? this.notchCustomColorHex,
      drawerColorHex: drawerColorHex ?? this.drawerColorHex,
      notchIconStyle: notchIconStyle ?? this.notchIconStyle,
      notchSize: notchSize ?? this.notchSize,
      notchAnchor: notchAnchor ?? this.notchAnchor,
      notchPosX: notchPosX ?? this.notchPosX,
      notchPosY: notchPosY ?? this.notchPosY,
      notchDraggable: notchDraggable ?? this.notchDraggable,
      notchSnapToEdge: notchSnapToEdge ?? this.notchSnapToEdge,
      notchAutoFade: notchAutoFade ?? this.notchAutoFade,
      notchLongPressAction: notchLongPressAction ?? this.notchLongPressAction,
      javascriptEnabled: javascriptEnabled ?? this.javascriptEnabled,
      cookiesEnabled: cookiesEnabled ?? this.cookiesEnabled,
      thirdPartyCookiesEnabled:
          thirdPartyCookiesEnabled ?? this.thirdPartyCookiesEnabled,
      popupBlockingEnabled: popupBlockingEnabled ?? this.popupBlockingEnabled,
      trackerBlockingEnabled:
          trackerBlockingEnabled ?? this.trackerBlockingEnabled,
      httpsOnlyEnabled: httpsOnlyEnabled ?? this.httpsOnlyEnabled,
      hardwareAccelerationEnabled:
          hardwareAccelerationEnabled ?? this.hardwareAccelerationEnabled,
      backgroundPlaybackEnabled:
          backgroundPlaybackEnabled ?? this.backgroundPlaybackEnabled,
      adBlockerEnabled: adBlockerEnabled ?? this.adBlockerEnabled,
      filterListsLastUpdated:
          filterListsLastUpdated ?? this.filterListsLastUpdated,
      enabledFilterLists: enabledFilterLists ?? this.enabledFilterLists,
      disabledFilterLists: disabledFilterLists ?? this.disabledFilterLists,
      customFilterLists: customFilterLists ?? this.customFilterLists,
      whitelistedHosts: whitelistedHosts ?? this.whitelistedHosts,
      userAgentMode: userAgentMode ?? this.userAgentMode,
      customUserAgent: customUserAgent ?? this.customUserAgent,
      pinchToZoomEnabled: pinchToZoomEnabled ?? this.pinchToZoomEnabled,
      openLinksExternally: openLinksExternally ?? this.openLinksExternally,
      loadImagesEnabled: loadImagesEnabled ?? this.loadImagesEnabled,
      autoRefreshEnabled: autoRefreshEnabled ?? this.autoRefreshEnabled,
      autoRefreshInterval: autoRefreshInterval ?? this.autoRefreshInterval,
      restorePreviousSession:
          restorePreviousSession ?? this.restorePreviousSession,
      lastActiveAppId: lastActiveAppId ?? this.lastActiveAppId,
      customCatalogUrls: customCatalogUrls ?? this.customCatalogUrls,
      catalogSources: catalogSources ?? this.catalogSources,
      showBuiltInCatalog: showBuiltInCatalog ?? this.showBuiltInCatalog,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
      lastUpdateCheckAt: lastUpdateCheckAt ?? this.lastUpdateCheckAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'forceDarkModeForWebsites': forceDarkModeForWebsites,
        'defaultMode': defaultMode.name,
        'defaultTextZoom': defaultTextZoom,
        'twoFingerReloadEnabled': twoFingerReloadEnabled,
        'hideNotch': hideNotch,
        'notchTransparency': notchTransparency,
        'notchAppearance': notchAppearance,
        'notchEffect': notchEffect,
        'notchColorMode': notchColorMode,
        'notchCustomColorHex': notchCustomColorHex,
        'drawerColorHex': drawerColorHex,
        'notchIconStyle': notchIconStyle,
        'notchSize': notchSize,
        'notchAnchor': notchAnchor,
        'notchPosX': notchPosX,
        'notchPosY': notchPosY,
        'notchDraggable': notchDraggable,
        'notchSnapToEdge': notchSnapToEdge,
        'notchAutoFade': notchAutoFade,
        'notchLongPressAction': notchLongPressAction,
        'javascriptEnabled': javascriptEnabled,
        'cookiesEnabled': cookiesEnabled,
        'thirdPartyCookiesEnabled': thirdPartyCookiesEnabled,
        'popupBlockingEnabled': popupBlockingEnabled,
        'trackerBlockingEnabled': trackerBlockingEnabled,
        'httpsOnlyEnabled': httpsOnlyEnabled,
        'hardwareAccelerationEnabled': hardwareAccelerationEnabled,
        'backgroundPlaybackEnabled': backgroundPlaybackEnabled,
        'adBlockerEnabled': adBlockerEnabled,
        'filterListsLastUpdated': filterListsLastUpdated?.toIso8601String(),
        'enabledFilterLists': enabledFilterLists,
        'disabledFilterLists': disabledFilterLists,
        'customFilterLists': customFilterLists,
        'whitelistedHosts': whitelistedHosts,
        'userAgentMode': userAgentMode.name,
        'customUserAgent': customUserAgent,
        'pinchToZoomEnabled': pinchToZoomEnabled,
        'openLinksExternally': openLinksExternally,
        'loadImagesEnabled': loadImagesEnabled,
        'autoRefreshEnabled': autoRefreshEnabled,
        'autoRefreshInterval': autoRefreshInterval,
        'restorePreviousSession': restorePreviousSession,
        'lastActiveAppId': lastActiveAppId,
        'customCatalogUrls': customCatalogUrls,
        'catalogSources': catalogSources.map((s) => s.toJson()).toList(),
        'showBuiltInCatalog': showBuiltInCatalog,
        'autoCheckUpdates': autoCheckUpdates,
        'lastUpdateCheckAt': lastUpdateCheckAt?.toIso8601String(),
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        themeMode: ThemeMode.values.firstWhere(
          (e) => e.name == json['themeMode'],
          orElse: () => ThemeMode.dark,
        ),
        forceDarkModeForWebsites:
            json['forceDarkModeForWebsites'] as bool? ?? false,
        defaultMode: AppDefaultMode.values.firstWhere(
          (e) => e.name == json['defaultMode'],
          orElse: () => AppDefaultMode.mobile,
        ),
        defaultTextZoom:
            (json['defaultTextZoom'] as num?)?.toInt().clamp(70, 160) ?? 100,
        twoFingerReloadEnabled:
            json['twoFingerReloadEnabled'] as bool? ?? false,
        hideNotch: json['hideNotch'] as bool? ?? false,
        notchTransparency:
            ((json['notchTransparency'] as num?)?.toDouble() ?? 0.72)
                .clamp(0.10, 1.0),
        notchAppearance: _normalizeNotchAppearance(
          json['notchAppearance'] as String?,
        ),
        notchEffect: _validateOption(
          json['notchEffect'] as String?,
          const {'glass', 'glow', 'solid', 'minimal'},
          'glass',
        ),
        notchColorMode: _validateOption(
          json['notchColorMode'] as String?,
          const {'theme', 'site', 'accent', 'mono', 'custom'},
          'theme',
        ),
        notchCustomColorHex: _normalizeHexColor(
          json['notchCustomColorHex'] as String?,
          fallback: '#0A1628',
        ),
        drawerColorHex: _normalizeDrawerColor(
          json['drawerColorHex'] as String?,
        ),
        notchIconStyle: _validateOption(
          json['notchIconStyle'] as String?,
          const {'chevron', 'menu', 'spark', 'favicon', 'none'},
          'chevron',
        ),
        notchSize: _validateOption(
          json['notchSize'] as String?,
          const {'small', 'medium', 'large'},
          'medium',
        ),
        notchAnchor: _validateOption(
          json['notchAnchor'] as String?,
          const {'top', 'left', 'right', 'bottom', 'free'},
          'top',
        ),
        notchPosX: ((json['notchPosX'] as num?)?.toDouble() ?? 0.5)
            .clamp(0.0, 1.0),
        notchPosY: ((json['notchPosY'] as num?)?.toDouble() ?? 0.0)
            .clamp(0.0, 1.0),
        notchDraggable: json['notchDraggable'] as bool? ?? true,
        notchSnapToEdge: json['notchSnapToEdge'] as bool? ?? true,
        notchAutoFade: json['notchAutoFade'] as bool? ?? false,
        notchLongPressAction: _validateOption(
          json['notchLongPressAction'] as String?,
          const {'none', 'back', 'reload', 'pip', 'shield', 'home'},
          'back',
        ),
        javascriptEnabled: json['javascriptEnabled'] as bool? ?? true,
        cookiesEnabled: json['cookiesEnabled'] as bool? ?? true,
        thirdPartyCookiesEnabled:
            json['thirdPartyCookiesEnabled'] as bool? ?? true,
        popupBlockingEnabled: json['popupBlockingEnabled'] as bool? ?? true,
        trackerBlockingEnabled: json['trackerBlockingEnabled'] as bool? ?? true,
        httpsOnlyEnabled: json['httpsOnlyEnabled'] as bool? ?? true,
        hardwareAccelerationEnabled:
            json['hardwareAccelerationEnabled'] as bool? ?? true,
        backgroundPlaybackEnabled:
            json['backgroundPlaybackEnabled'] as bool? ?? false,
        adBlockerEnabled: json['adBlockerEnabled'] as bool? ?? true,
        filterListsLastUpdated: json['filterListsLastUpdated'] != null
            ? DateTime.tryParse(json['filterListsLastUpdated'] as String)
            : null,
        enabledFilterLists: (json['enabledFilterLists'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        disabledFilterLists: (json['disabledFilterLists'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        customFilterLists: (json['customFilterLists'] as List<dynamic>?)
                ?.whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList() ??
            const [],
        whitelistedHosts: (json['whitelistedHosts'] as List<dynamic>?)
                ?.map((e) => e.toString().toLowerCase())
                .toList() ??
            const [],
        userAgentMode: UserAgentMode.values.firstWhere(
          (e) => e.name == json['userAgentMode'],
          orElse: () => UserAgentMode.defaultAgent,
        ),
        customUserAgent: json['customUserAgent'] as String? ?? '',
        pinchToZoomEnabled: json['pinchToZoomEnabled'] as bool? ?? true,
        openLinksExternally: json['openLinksExternally'] as bool? ?? false,
        loadImagesEnabled: json['loadImagesEnabled'] as bool? ?? true,
        autoRefreshEnabled: json['autoRefreshEnabled'] as bool? ?? false,
        autoRefreshInterval:
            (json['autoRefreshInterval'] as num?)?.toInt().clamp(5, 3600) ?? 30,
        restorePreviousSession:
            json['restorePreviousSession'] as bool? ?? false,
        lastActiveAppId: json['lastActiveAppId'] as String? ?? '',
        customCatalogUrls: (json['customCatalogUrls'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        catalogSources: _decodeCatalogSources(json),
        showBuiltInCatalog: json['showBuiltInCatalog'] as bool? ?? true,
        autoCheckUpdates: json['autoCheckUpdates'] as bool? ?? true,
        lastUpdateCheckAt: json['lastUpdateCheckAt'] != null
            ? DateTime.tryParse(json['lastUpdateCheckAt'] as String)
            : null,
      );

  static List<CatalogFeedSource> _decodeCatalogSources(
    Map<String, dynamic> json,
  ) {
    final parsed = (json['catalogSources'] as List<dynamic>?)
            ?.whereType<Map>()
            .map((e) => CatalogFeedSource.fromJson(Map<String, dynamic>.from(e)))
            .where((s) => s.id.isNotEmpty)
            .toList() ??
        <CatalogFeedSource>[];

    // Migrate any legacy plain URL strings into CatalogFeedSource records
    final legacyUrls = (json['customCatalogUrls'] as List<dynamic>?)
            ?.map((e) => e.toString().trim())
            .where((u) => u.isNotEmpty)
            .toList() ??
        const <String>[];
    final existingUrls = parsed.map((s) => s.url).toSet();
    for (final url in legacyUrls) {
      if (existingUrls.add(url)) {
        final host = Uri.tryParse(url)?.host.replaceFirst(RegExp(r'^www\.'), '');
        parsed.add(
          CatalogFeedSource(
            id: 'url_${url.hashCode.toUnsigned(32)}',
            name: host?.isNotEmpty == true ? host! : 'Custom Catalog',
            url: url,
            isLocal: false,
            enabled: true,
          ),
        );
      }
    }
    return parsed;
  }

  static String _normalizeNotchAppearance(String? raw) {
    if (raw == 'dot') return 'orb';
    return _validateOption(
      raw,
      const {'pill', 'edge_tab', 'orb', 'bar', 'capsule', 'squircle', 'ring'},
      'pill',
    );
  }

  static String _validateOption(
    String? raw,
    Set<String> allowed,
    String fallback,
  ) {
    if (raw != null && allowed.contains(raw)) return raw;
    return fallback;
  }

  static String _normalizeHexColor(String? raw, {required String fallback}) {
    if (raw == null) return fallback;
    final trimmed = raw.trim().toUpperCase();
    if (RegExp(r'^#[0-9A-F]{6}$').hasMatch(trimmed)) return trimmed;
    return fallback;
  }

  static String _normalizeDrawerColor(String? raw) {
    if (raw == null) return '';
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == 'site') return trimmed;
    final upper = trimmed.toUpperCase();
    if (RegExp(r'^#[0-9A-F]{6}$').hasMatch(upper)) return upper;
    return '';
  }
}

enum AppDefaultMode { mobile, desktop }

enum UserAgentMode { defaultAgent, desktop, custom }
