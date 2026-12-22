import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/app_logger.dart';
import '../../shield/data/filter_list_manager.dart';
import '../../website_app/presentation/web_app_provider.dart';
import '../../website_library/domain/library_models.dart';
import '../domain/app_settings.dart';

class AppSettingsNotifier extends StateNotifier<AppSettings> {
  final SharedPreferences _prefs;
  static const _key = 'web2dock_app_settings';
  static const _legacyKey = 'webnest_app_settings';

  AppSettingsNotifier(this._prefs) : super(const AppSettings()) {
    _load();
  }

  void _load() {
    final raw = _prefs.getString(_key) ?? _prefs.getString(_legacyKey);
    if (raw != null) {
      try {
        final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
        state = AppSettings.fromJson(jsonMap);
        if (!_prefs.containsKey(_key)) {
          _prefs.setString(_key, jsonEncode(state.toJson()));
        }
      } catch (e) {
        AppLogger.warn('AppSettingsNotifier', 'Failed to parse settings, resetting', e);
        state = const AppSettings();
      }
    }
  }

  Future<void> _save() async {
    await _prefs.setString(_key, jsonEncode(state.toJson()));
  }

  Future<void> setThemeMode(ThemeMode value) async {
    state = state.copyWith(themeMode: value);
    await _save();
  }

  Future<void> setTwoFingerReloadEnabled(bool value) async {
    state = state.copyWith(twoFingerReloadEnabled: value);
    await _save();
  }

  Future<void> setJavascriptEnabled(bool value) async {
    state = state.copyWith(javascriptEnabled: value);
    await _save();
  }

  Future<void> setCookiesEnabled(bool value) async {
    state = state.copyWith(cookiesEnabled: value);
    await _save();
  }

  Future<void> setThirdPartyCookiesEnabled(bool value) async {
    state = state.copyWith(thirdPartyCookiesEnabled: value);
    await _save();
  }

  Future<void> setPopupBlockingEnabled(bool value) async {
    state = state.copyWith(popupBlockingEnabled: value);
    await _save();
  }

  Future<void> setTrackerBlockingEnabled(bool value) async {
    state = state.copyWith(trackerBlockingEnabled: value);
    await _save();
    await FilterListManager.syncWithEngine(state);
  }

  Future<void> setHttpsOnlyEnabled(bool value) async {
    state = state.copyWith(httpsOnlyEnabled: value);
    await _save();
  }

  Future<void> setForceDarkMode(bool value) async {
    state = state.copyWith(forceDarkModeForWebsites: value);
    await _save();
  }

  Future<void> setDefaultMode(AppDefaultMode value) async {
    state = state.copyWith(defaultMode: value);
    await _save();
  }

  Future<void> setDefaultTextZoom(int value) async {
    state = state.copyWith(defaultTextZoom: value.clamp(70, 160));
    await _save();
  }

  Future<void> setHardwareAcceleration(bool value) async {
    state = state.copyWith(hardwareAccelerationEnabled: value);
    await _save();
  }

  Future<void> setBackgroundPlayback(bool value) async {
    state = state.copyWith(backgroundPlaybackEnabled: value);
    await _save();
  }

  Future<void> setAdBlockerEnabled(bool value) async {
    state = state.copyWith(adBlockerEnabled: value);
    await _save();
    await FilterListManager.syncWithEngine(state);
  }

  Future<void> markFilterListsUpdated() async {
    state = state.copyWith(filterListsLastUpdated: DateTime.now());
    await _save();
  }

  Future<void> setUserAgentMode(UserAgentMode value) async {
    state = state.copyWith(userAgentMode: value);
    await _save();
  }

  Future<void> setCustomUserAgent(String value) async {
    state = state.copyWith(customUserAgent: value);
    await _save();
  }

  Future<void> setRestorePreviousSession(bool value) async {
    state = state.copyWith(restorePreviousSession: value);
    await _save();
  }

  Future<void> setLastActiveAppId(String appId) async {
    if (state.lastActiveAppId == appId) return;
    state = state.copyWith(lastActiveAppId: appId);
    await _save();
  }

  Future<void> setAutoRefreshEnabled(bool value) async {
    state = state.copyWith(autoRefreshEnabled: value);
    await _save();
  }

  Future<void> setAutoRefreshInterval(int value) async {
    state = state.copyWith(autoRefreshInterval: value.clamp(5, 3600));
    await _save();
  }

  Future<void> setPinchToZoomEnabled(bool value) async {
    state = state.copyWith(pinchToZoomEnabled: value);
    await _save();
  }

  Future<void> setOpenLinksExternally(bool value) async {
    state = state.copyWith(openLinksExternally: value);
    await _save();
  }

  Future<void> setLoadImagesEnabled(bool value) async {
    state = state.copyWith(loadImagesEnabled: value);
    await _save();
  }

  Future<void> addWhitelistedHost(String host) async {
    final normalized = host.trim().toLowerCase();
    if (normalized.isEmpty || state.whitelistedHosts.contains(normalized)) return;
    state = state.copyWith(whitelistedHosts: [...state.whitelistedHosts, normalized]);
    await _save();
  }

  Future<void> removeWhitelistedHost(String host) async {
    final normalized = host.trim().toLowerCase();
    state = state.copyWith(
      whitelistedHosts: state.whitelistedHosts.where((h) => h != normalized).toList(),
    );
    await _save();
  }

  Future<void> addCustomCatalogUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty || state.customCatalogUrls.contains(trimmed)) return;
    final host = Uri.tryParse(trimmed)?.host.replaceFirst(RegExp(r'^www\.'), '');
    final source = CatalogFeedSource(
      id: 'url_${trimmed.hashCode.toUnsigned(32)}',
      name: host?.isNotEmpty == true ? host! : 'Custom Catalog',
      url: trimmed,
      isLocal: false,
      enabled: true,
    );
    final updatedSources = [
      ...state.catalogSources.where((s) => s.url != trimmed),
      source,
    ];
    state = state.copyWith(
      customCatalogUrls: [...state.customCatalogUrls, trimmed],
      catalogSources: updatedSources,
    );
    await _save();
  }

  Future<void> removeCustomCatalogUrl(String url) async {
    state = state.copyWith(
      customCatalogUrls: state.customCatalogUrls.where((u) => u != url).toList(),
      catalogSources: state.catalogSources.where((s) => s.url != url).toList(),
    );
    await _save();
  }

  Future<void> upsertCatalogSource(CatalogFeedSource source) async {
    final existingIdx = state.catalogSources.indexWhere(
      (s) => s.id == source.id || (!source.isLocal && s.url == source.url),
    );
    final updated = List<CatalogFeedSource>.from(state.catalogSources);
    if (existingIdx >= 0) {
      updated[existingIdx] = source;
    } else {
      updated.add(source);
    }
    final urls = updated
        .where((s) => !s.isLocal && s.url.isNotEmpty)
        .map((s) => s.url)
        .toList();
    state = state.copyWith(
      catalogSources: updated,
      customCatalogUrls: urls,
    );
    await _save();
  }

  Future<void> removeCatalogSource(String sourceId) async {
    final updated =
        state.catalogSources.where((s) => s.id != sourceId).toList();
    final urls = updated
        .where((s) => !s.isLocal && s.url.isNotEmpty)
        .map((s) => s.url)
        .toList();
    state = state.copyWith(
      catalogSources: updated,
      customCatalogUrls: urls,
    );
    await _save();
  }

  Future<void> setShowBuiltInCatalog(bool value) async {
    state = state.copyWith(showBuiltInCatalog: value);
    await _save();
  }

  Future<void> setAutoCheckUpdates(bool value) async {
    state = state.copyWith(autoCheckUpdates: value);
    await _save();
  }

  Future<void> markUpdateChecked() async {
    state = state.copyWith(lastUpdateCheckAt: DateTime.now());
    await _save();
  }

  Future<void> updateSettings(AppSettings settings) async {
    state = settings;
    await _save();
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettings>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return AppSettingsNotifier(prefs);
});
