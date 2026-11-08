import 'package:flutter/foundation.dart';

const _unset = Object();

/// A WebApp represents a single website installed as an isolated standalone app in Web2Dock.
@immutable
class WebApp {
  final String id;
  final String url;
  final String name;
  final String faviconUrl;
  final String themeColorHex;
  final bool shieldEnabled;
  final bool desktopMode;
  final String customUserAgent;
  final bool isIncognito;
  final bool isBiometricLocked;
  final bool shortcutInstalled;
  final bool isFavorite;
  final DateTime? lastUsed;
  final String customDisplayName;
  final String customShortName;
  final String customIconPath;
  final String folderId;

  /// Stores category ID (consistent across library, catalog, add, and rename).
  final String category;
  final int sortOrder;
  final List<String> whitelistedHosts;

  // Per-app setting overrides (null = inherit global AppSettings)
  final bool? jsEnabledOverride;
  final bool? cookiesEnabledOverride;
  final bool? thirdPartyCookiesEnabledOverride;
  final bool? desktopModeOverride;
  final bool? shieldEnabledOverride;
  final bool? autoRefreshEnabledOverride;
  final int? autoRefreshIntervalOverride;
  final bool? pinchToZoomEnabledOverride;
  final bool? openLinksExternallyOverride;
  final bool? loadImagesEnabledOverride;
  final bool? httpsOnlyOverride;
  final int? textZoomOverride;

  const WebApp({
    required this.id,
    required this.url,
    required this.name,
    this.faviconUrl = '',
    this.themeColorHex = '#6366F1',
    this.shieldEnabled = true,
    this.desktopMode = false,
    this.customUserAgent = '',
    this.isIncognito = false,
    this.isBiometricLocked = false,
    this.shortcutInstalled = false,
    this.isFavorite = false,
    this.lastUsed,
    this.customDisplayName = '',
    this.customShortName = '',
    this.customIconPath = '',
    this.folderId = '',
    this.category = '',
    this.sortOrder = 0,
    this.whitelistedHosts = const [],
    this.jsEnabledOverride,
    this.cookiesEnabledOverride,
    this.thirdPartyCookiesEnabledOverride,
    this.desktopModeOverride,
    this.shieldEnabledOverride,
    this.autoRefreshEnabledOverride,
    this.autoRefreshIntervalOverride,
    this.pinchToZoomEnabledOverride,
    this.openLinksExternallyOverride,
    this.loadImagesEnabledOverride,
    this.httpsOnlyOverride,
    this.textZoomOverride,
  });

  String get effectiveDisplayName =>
      customDisplayName.trim().isNotEmpty ? customDisplayName.trim() : name;

  String get effectiveCardName => customShortName.trim().isNotEmpty
      ? customShortName.trim()
      : effectiveDisplayName;

  WebApp copyWith({
    String? id,
    String? url,
    String? name,
    String? faviconUrl,
    String? themeColorHex,
    bool? shieldEnabled,
    bool? desktopMode,
    String? customUserAgent,
    bool? isIncognito,
    bool? isBiometricLocked,
    bool? shortcutInstalled,
    bool? isFavorite,
    Object? lastUsed = _unset,
    String? customDisplayName,
    String? customShortName,
    String? customIconPath,
    String? folderId,
    String? category,
    int? sortOrder,
    List<String>? whitelistedHosts,
    Object? jsEnabledOverride = _unset,
    Object? cookiesEnabledOverride = _unset,
    Object? thirdPartyCookiesEnabledOverride = _unset,
    Object? desktopModeOverride = _unset,
    Object? shieldEnabledOverride = _unset,
    Object? autoRefreshEnabledOverride = _unset,
    Object? autoRefreshIntervalOverride = _unset,
    Object? pinchToZoomEnabledOverride = _unset,
    Object? openLinksExternallyOverride = _unset,
    Object? loadImagesEnabledOverride = _unset,
    Object? httpsOnlyOverride = _unset,
    Object? textZoomOverride = _unset,
  }) {
    return WebApp(
      id: id ?? this.id,
      url: url ?? this.url,
      name: name ?? this.name,
      faviconUrl: faviconUrl ?? this.faviconUrl,
      themeColorHex: themeColorHex ?? this.themeColorHex,
      shieldEnabled: shieldEnabled ?? this.shieldEnabled,
      desktopMode: desktopMode ?? this.desktopMode,
      customUserAgent: customUserAgent ?? this.customUserAgent,
      isIncognito: isIncognito ?? this.isIncognito,
      isBiometricLocked: isBiometricLocked ?? this.isBiometricLocked,
      shortcutInstalled: shortcutInstalled ?? this.shortcutInstalled,
      isFavorite: isFavorite ?? this.isFavorite,
      lastUsed: identical(lastUsed, _unset)
          ? this.lastUsed
          : lastUsed as DateTime?,
      customDisplayName: customDisplayName ?? this.customDisplayName,
      customShortName: customShortName ?? this.customShortName,
      customIconPath: customIconPath ?? this.customIconPath,
      folderId: folderId ?? this.folderId,
      category: category ?? this.category,
      sortOrder: sortOrder ?? this.sortOrder,
      whitelistedHosts: whitelistedHosts != null
          ? List<String>.unmodifiable(whitelistedHosts)
          : this.whitelistedHosts,
      jsEnabledOverride: identical(jsEnabledOverride, _unset)
          ? this.jsEnabledOverride
          : jsEnabledOverride as bool?,
      cookiesEnabledOverride: identical(cookiesEnabledOverride, _unset)
          ? this.cookiesEnabledOverride
          : cookiesEnabledOverride as bool?,
      thirdPartyCookiesEnabledOverride:
          identical(thirdPartyCookiesEnabledOverride, _unset)
          ? this.thirdPartyCookiesEnabledOverride
          : thirdPartyCookiesEnabledOverride as bool?,
      desktopModeOverride: identical(desktopModeOverride, _unset)
          ? this.desktopModeOverride
          : desktopModeOverride as bool?,
      shieldEnabledOverride: identical(shieldEnabledOverride, _unset)
          ? this.shieldEnabledOverride
          : shieldEnabledOverride as bool?,
      autoRefreshEnabledOverride: identical(autoRefreshEnabledOverride, _unset)
          ? this.autoRefreshEnabledOverride
          : autoRefreshEnabledOverride as bool?,
      autoRefreshIntervalOverride:
          identical(autoRefreshIntervalOverride, _unset)
          ? this.autoRefreshIntervalOverride
          : autoRefreshIntervalOverride as int?,
      pinchToZoomEnabledOverride: identical(pinchToZoomEnabledOverride, _unset)
          ? this.pinchToZoomEnabledOverride
          : pinchToZoomEnabledOverride as bool?,
      openLinksExternallyOverride:
          identical(openLinksExternallyOverride, _unset)
          ? this.openLinksExternallyOverride
          : openLinksExternallyOverride as bool?,
      loadImagesEnabledOverride: identical(loadImagesEnabledOverride, _unset)
          ? this.loadImagesEnabledOverride
          : loadImagesEnabledOverride as bool?,
      httpsOnlyOverride: identical(httpsOnlyOverride, _unset)
          ? this.httpsOnlyOverride
          : httpsOnlyOverride as bool?,
      textZoomOverride: identical(textZoomOverride, _unset)
          ? this.textZoomOverride
          : textZoomOverride as int?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'url': url,
    'name': name,
    'faviconUrl': faviconUrl,
    'themeColorHex': themeColorHex,
    'shieldEnabled': shieldEnabled,
    'desktopMode': desktopMode,
    'customUserAgent': customUserAgent,
    'isIncognito': isIncognito,
    'isBiometricLocked': isBiometricLocked,
    'shortcutInstalled': shortcutInstalled,
    'isFavorite': isFavorite,
    'lastUsed': lastUsed?.toIso8601String(),
    'customDisplayName': customDisplayName,
    'customShortName': customShortName,
    'customIconPath': customIconPath,
    'folderId': folderId,
    'category': category,
    'sortOrder': sortOrder,
    'whitelistedHosts': whitelistedHosts,
    'jsEnabledOverride': jsEnabledOverride,
    'cookiesEnabledOverride': cookiesEnabledOverride,
    'thirdPartyCookiesEnabledOverride': thirdPartyCookiesEnabledOverride,
    'desktopModeOverride': desktopModeOverride,
    'shieldEnabledOverride': shieldEnabledOverride,
    'autoRefreshEnabledOverride': autoRefreshEnabledOverride,
    'autoRefreshIntervalOverride': autoRefreshIntervalOverride,
    'pinchToZoomEnabledOverride': pinchToZoomEnabledOverride,
    'openLinksExternallyOverride': openLinksExternallyOverride,
    'loadImagesEnabledOverride': loadImagesEnabledOverride,
    'httpsOnlyOverride': httpsOnlyOverride,
    'textZoomOverride': textZoomOverride,
  };

  factory WebApp.fromJson(Map<String, dynamic> json) {
    DateTime? parsedLastUsed;
    final rawDate = json['lastUsed'];
    if (rawDate is String && rawDate.isNotEmpty) {
      parsedLastUsed = DateTime.tryParse(rawDate);
    }

    final rawWhitelist = json['whitelistedHosts'];
    final whitelisted = rawWhitelist is List
        ? List<String>.unmodifiable(rawWhitelist.whereType<String>())
        : const <String>[];

    return WebApp(
      id: (json['id'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      faviconUrl: (json['faviconUrl'] as String?) ?? '',
      themeColorHex: (json['themeColorHex'] as String?) ?? '#6366F1',
      shieldEnabled: (json['shieldEnabled'] as bool?) ?? true,
      desktopMode: (json['desktopMode'] as bool?) ?? false,
      customUserAgent: (json['customUserAgent'] as String?) ?? '',
      isIncognito: (json['isIncognito'] as bool?) ?? false,
      isBiometricLocked: (json['isBiometricLocked'] as bool?) ?? false,
      shortcutInstalled: (json['shortcutInstalled'] as bool?) ?? false,
      isFavorite: (json['isFavorite'] as bool?) ?? false,
      lastUsed: parsedLastUsed,
      customDisplayName: (json['customDisplayName'] as String?) ?? '',
      customShortName: (json['customShortName'] as String?) ?? '',
      customIconPath: (json['customIconPath'] as String?) ?? '',
      folderId: (json['folderId'] as String?) ?? '',
      category: (json['category'] as String?) ?? '',
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      whitelistedHosts: whitelisted,
      jsEnabledOverride: json['jsEnabledOverride'] as bool?,
      cookiesEnabledOverride: json['cookiesEnabledOverride'] as bool?,
      thirdPartyCookiesEnabledOverride:
          json['thirdPartyCookiesEnabledOverride'] as bool?,
      desktopModeOverride: json['desktopModeOverride'] as bool?,
      shieldEnabledOverride: json['shieldEnabledOverride'] as bool?,
      autoRefreshEnabledOverride: json['autoRefreshEnabledOverride'] as bool?,
      autoRefreshIntervalOverride: (json['autoRefreshIntervalOverride'] as num?)
          ?.toInt(),
      pinchToZoomEnabledOverride: json['pinchToZoomEnabledOverride'] as bool?,
      openLinksExternallyOverride: json['openLinksExternallyOverride'] as bool?,
      loadImagesEnabledOverride: json['loadImagesEnabledOverride'] as bool?,
      httpsOnlyOverride: json['httpsOnlyOverride'] as bool?,
      textZoomOverride: (json['textZoomOverride'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WebApp &&
        other.id == id &&
        other.url == url &&
        other.name == name &&
        other.faviconUrl == faviconUrl &&
        other.themeColorHex == themeColorHex &&
        other.shieldEnabled == shieldEnabled &&
        other.desktopMode == desktopMode &&
        other.customUserAgent == customUserAgent &&
        other.isIncognito == isIncognito &&
        other.isBiometricLocked == isBiometricLocked &&
        other.shortcutInstalled == shortcutInstalled &&
        other.isFavorite == isFavorite &&
        other.lastUsed == lastUsed &&
        other.customDisplayName == customDisplayName &&
        other.customShortName == customShortName &&
        other.customIconPath == customIconPath &&
        other.folderId == folderId &&
        other.category == category &&
        other.sortOrder == sortOrder &&
        listEquals(other.whitelistedHosts, whitelistedHosts) &&
        other.jsEnabledOverride == jsEnabledOverride &&
        other.cookiesEnabledOverride == cookiesEnabledOverride &&
        other.thirdPartyCookiesEnabledOverride ==
            thirdPartyCookiesEnabledOverride &&
        other.desktopModeOverride == desktopModeOverride &&
        other.shieldEnabledOverride == shieldEnabledOverride &&
        other.autoRefreshEnabledOverride == autoRefreshEnabledOverride &&
        other.autoRefreshIntervalOverride == autoRefreshIntervalOverride &&
        other.pinchToZoomEnabledOverride == pinchToZoomEnabledOverride &&
        other.openLinksExternallyOverride == openLinksExternallyOverride &&
        other.loadImagesEnabledOverride == loadImagesEnabledOverride &&
        other.httpsOnlyOverride == httpsOnlyOverride &&
        other.textZoomOverride == textZoomOverride;
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    url,
    name,
    faviconUrl,
    themeColorHex,
    shieldEnabled,
    desktopMode,
    customUserAgent,
    isIncognito,
    isBiometricLocked,
    shortcutInstalled,
    isFavorite,
    lastUsed,
    customDisplayName,
    customShortName,
    customIconPath,
    folderId,
    category,
    sortOrder,
    Object.hashAll(whitelistedHosts),
    jsEnabledOverride,
    cookiesEnabledOverride,
    thirdPartyCookiesEnabledOverride,
    desktopModeOverride,
    shieldEnabledOverride,
    autoRefreshEnabledOverride,
    autoRefreshIntervalOverride,
    pinchToZoomEnabledOverride,
    openLinksExternallyOverride,
    loadImagesEnabledOverride,
    httpsOnlyOverride,
    textZoomOverride,
  ]);
}

@immutable
class WebsiteMetadata {
  final String resolvedUrl;
  final String title;
  final String faviconUrl;
  final String themeColorHex;
  final String manifestName;

  const WebsiteMetadata({
    required this.resolvedUrl,
    required this.title,
    required this.faviconUrl,
    required this.themeColorHex,
    required this.manifestName,
  });

  static const empty = WebsiteMetadata(
    resolvedUrl: '',
    title: '',
    faviconUrl: '',
    themeColorHex: '#6366F1',
    manifestName: '',
  );
}
