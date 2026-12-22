import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/app_logger.dart';
import '../../website_app/presentation/web_app_provider.dart';

enum PermissionState { prompt, granted, denied }

/// Supported WebView permission resources that are genuinely wired to Android OS permissions.
class WebPermissionResources {
  WebPermissionResources._();

  static const String camera = 'Camera';
  static const String microphone = 'Microphone';
  static const String location = 'Location';
  static const String protectedMedia = 'Protected Media';

  static const List<String> all = [
    camera,
    microphone,
    location,
    protectedMedia,
  ];
}

class AppPermissions {
  final Map<String, PermissionState> defaultPermissions;
  final Map<String, Map<String, PermissionState>> sitePermissions;

  const AppPermissions({
    required this.defaultPermissions,
    required this.sitePermissions,
  });

  AppPermissions copyWith({
    Map<String, PermissionState>? defaultPermissions,
    Map<String, Map<String, PermissionState>>? sitePermissions,
  }) {
    return AppPermissions(
      defaultPermissions: defaultPermissions ?? this.defaultPermissions,
      sitePermissions: sitePermissions ?? this.sitePermissions,
    );
  }

  factory AppPermissions.initial() {
    return const AppPermissions(
      defaultPermissions: {
        WebPermissionResources.camera: PermissionState.denied,
        WebPermissionResources.microphone: PermissionState.denied,
        WebPermissionResources.location: PermissionState.denied,
        WebPermissionResources.protectedMedia: PermissionState.prompt,
      },
      sitePermissions: {},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'defaultPermissions': defaultPermissions.map((k, v) => MapEntry(k, v.name)),
      'sitePermissions': sitePermissions.map(
        (k, v) => MapEntry(k, v.map((k2, v2) => MapEntry(k2, v2.name))),
      ),
    };
  }

  factory AppPermissions.fromJson(Map<String, dynamic> json) {
    final base = Map<String, PermissionState>.from(AppPermissions.initial().defaultPermissions);
    final rawDefaults = json['defaultPermissions'] as Map<String, dynamic>?;
    if (rawDefaults != null) {
      for (final key in WebPermissionResources.all) {
        final rawVal = rawDefaults[key];
        if (rawVal is String) {
          base[key] = PermissionState.values.firstWhere(
            (e) => e.name == rawVal,
            orElse: () => PermissionState.prompt,
          );
        }
      }
    }

    final sp = <String, Map<String, PermissionState>>{};
    final rawSites = json['sitePermissions'] as Map<String, dynamic>?;
    if (rawSites != null) {
      for (final entry in rawSites.entries) {
        if (entry.value is Map) {
          final siteMap = <String, PermissionState>{};
          for (final sub in (entry.value as Map).entries) {
            final resKey = sub.key.toString();
            if (!WebPermissionResources.all.contains(resKey)) continue;
            siteMap[resKey] = PermissionState.values.firstWhere(
              (e) => e.name == sub.value,
              orElse: () => PermissionState.prompt,
            );
          }
          if (siteMap.isNotEmpty) {
            sp[entry.key] = siteMap;
          }
        }
      }
    }

    return AppPermissions(defaultPermissions: base, sitePermissions: sp);
  }
}

class PermissionsNotifier extends StateNotifier<AppPermissions> {
  final SharedPreferences _prefs;
  static const _key = 'web2dock_permissions';
  static const _legacyKey = 'webfusex_permissions';

  PermissionsNotifier(this._prefs) : super(AppPermissions.initial()) {
    _load();
  }

  void _load() {
    final str = _prefs.getString(_key) ?? _prefs.getString(_legacyKey);
    if (str != null) {
      try {
        state = AppPermissions.fromJson(jsonDecode(str) as Map<String, dynamic>);
        if (!_prefs.containsKey(_key)) {
          _prefs.setString(_key, jsonEncode(state.toJson()));
        }
      } catch (e) {
        AppLogger.warn('PermissionsNotifier', 'Failed to parse permissions', e);
        state = AppPermissions.initial();
      }
    }
  }

  Future<void> _save(AppPermissions newState) async {
    state = newState;
    await _prefs.setString(_key, jsonEncode(newState.toJson()));
  }

  Future<void> setDefaultPermission(String resource, PermissionState s) async {
    final dp = Map<String, PermissionState>.from(state.defaultPermissions);
    dp[resource] = s;
    await _save(state.copyWith(defaultPermissions: dp));
  }

  Future<void> setSitePermission(String origin, String resource, PermissionState s) async {
    final sp = Map<String, Map<String, PermissionState>>.from(state.sitePermissions);
    final siteMap = Map<String, PermissionState>.from(sp[origin] ?? {});
    siteMap[resource] = s;
    sp[origin] = siteMap;
    await _save(state.copyWith(sitePermissions: sp));
  }

  Future<void> removeSitePermission(String origin, String resource) async {
    final sp = Map<String, Map<String, PermissionState>>.from(state.sitePermissions);
    final siteMap = Map<String, PermissionState>.from(sp[origin] ?? {});
    siteMap.remove(resource);
    if (siteMap.isEmpty) {
      sp.remove(origin);
    } else {
      sp[origin] = siteMap;
    }
    await _save(state.copyWith(sitePermissions: sp));
  }

  Future<void> clearPermissionsForHost(String host) async {
    final normalized = host.toLowerCase();
    final sp = Map<String, Map<String, PermissionState>>.from(state.sitePermissions)
      ..removeWhere((origin, _) => origin.toLowerCase().contains(normalized));
    await _save(state.copyWith(sitePermissions: sp));
  }

  PermissionState getPermission(String origin, String resource) {
    final siteMap = state.sitePermissions[origin];
    if (siteMap != null && siteMap.containsKey(resource)) {
      return siteMap[resource]!;
    }
    return state.defaultPermissions[resource] ??
        (resource == WebPermissionResources.protectedMedia
            ? PermissionState.prompt
            : PermissionState.denied);
  }
}

final permissionsProvider =
    StateNotifierProvider<PermissionsNotifier, AppPermissions>((ref) {
  return PermissionsNotifier(ref.watch(sharedPreferencesProvider));
});
