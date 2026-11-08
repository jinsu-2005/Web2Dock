import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/app_logger.dart';
import '../../settings/presentation/app_settings_provider.dart';
import '../../website_app/presentation/web_app_provider.dart';
import '../data/catalog_repository.dart';
import '../domain/library_models.dart';

class CatalogState {
  final List<LibraryCategoryConfig> categories;
  final List<LibraryAppRuntime> allApps;
  final bool isLoading;
  final bool isCheckingHealth;
  final int healthCheckedCount;
  final int healthTotalCount;

  const CatalogState({
    this.categories = const [],
    this.allApps = const [],
    this.isLoading = false,
    this.isCheckingHealth = false,
    this.healthCheckedCount = 0,
    this.healthTotalCount = 0,
  });

  CatalogState copyWith({
    List<LibraryCategoryConfig>? categories,
    List<LibraryAppRuntime>? allApps,
    bool? isLoading,
    bool? isCheckingHealth,
    int? healthCheckedCount,
    int? healthTotalCount,
  }) {
    return CatalogState(
      categories: categories ?? this.categories,
      allApps: allApps ?? this.allApps,
      isLoading: isLoading ?? this.isLoading,
      isCheckingHealth: isCheckingHealth ?? this.isCheckingHealth,
      healthCheckedCount: healthCheckedCount ?? this.healthCheckedCount,
      healthTotalCount: healthTotalCount ?? this.healthTotalCount,
    );
  }
}

class CatalogNotifier extends StateNotifier<CatalogState> {
  final SharedPreferences _prefs;
  final Ref _ref;

  static const _cacheKey = 'web2dock_catalog_health_cache';

  CatalogNotifier(this._prefs, this._ref) : super(const CatalogState(isLoading: true)) {
    loadCatalog();
  }

  Map<String, LibraryAppMetadata> _readCache() {
    final raw = _prefs.getString(_cacheKey);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(k, LibraryAppMetadata.fromJson(Map<String, dynamic>.from(v as Map))),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeCache(Map<String, LibraryAppMetadata> cache) async {
    final encoded = cache.map((k, v) => MapEntry(k, v.toJson()));
    await _prefs.setString(_cacheKey, jsonEncode(encoded));
  }

  Future<void> loadCatalog() async {
    state = state.copyWith(isLoading: true);
    final builtIn = await CatalogRepository.loadBuiltInCatalog();

    final mergedCategories = <String, LibraryCategoryConfig>{
      for (final c in builtIn.categories) c.id: c,
    };
    final mergedApps = <String, LibraryAppConfig>{
      for (final a in builtIn.apps) a.id: a,
    };

    // Merge any user-configured custom JSON catalog feeds
    final customUrls = _ref.read(appSettingsProvider).customCatalogUrls;
    for (final feedUrl in customUrls) {
      final doc = await CatalogRepository.fetchCustomFeed(feedUrl);
      if (doc == null) continue;
      for (final cat in doc.categories) {
        mergedCategories.putIfAbsent(cat.id, () => cat);
      }
      for (final app in doc.apps) {
        mergedApps.putIfAbsent(app.id, () => app);
      }
    }

    final cache = _readCache();
    final runtimeApps = mergedApps.values.map((config) {
      final meta = cache[config.id] ?? CatalogRepository.buildInitialMetadata(config);
      return LibraryAppRuntime(config: config, metadata: meta);
    }).toList()
      ..sort((a, b) => b.config.priority.compareTo(a.config.priority));

    final sortedCats = mergedCategories.values.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    if (mounted) {
      state = state.copyWith(
        categories: sortedCats,
        allApps: runtimeApps,
        isLoading: false,
      );
    }
  }

  /// On-demand throttled catalog health validation (max 4 concurrent requests).
  /// Never auto-fires 50+ requests during widget build!
  Future<void> runHealthCheck() async {
    if (state.isCheckingHealth || state.allApps.isEmpty) return;

    final apps = List<LibraryAppRuntime>.from(state.allApps);
    final cache = _readCache();
    state = state.copyWith(
      isCheckingHealth: true,
      healthCheckedCount: 0,
      healthTotalCount: apps.length,
    );

    try {
      const batchSize = 4;
      for (var i = 0; i < apps.length; i += batchSize) {
        final end = (i + batchSize).clamp(0, apps.length);
        final chunk = apps.sublist(i, end);

        final results = await Future.wait(
          chunk.map((item) async {
            final updated = await CatalogRepository.probeAppHealth(
              item.config,
              item.metadata,
            );
            return LibraryAppRuntime(config: item.config, metadata: updated);
          }),
        );

        for (var j = 0; j < results.length; j++) {
          apps[i + j] = results[j];
          cache[results[j].config.id] = results[j].metadata;
        }

        if (!mounted) return;
        state = state.copyWith(
          allApps: List<LibraryAppRuntime>.from(apps),
          healthCheckedCount: end,
        );
      }
      await _writeCache(cache);
    } catch (e) {
      AppLogger.warn('CatalogNotifier', 'Health check interrupted', e);
    } finally {
      if (mounted) {
        state = state.copyWith(isCheckingHealth: false);
      }
    }
  }

  LibraryAppRuntime? findById(String id) {
    for (final item in state.allApps) {
      if (item.config.id == id) return item;
    }
    return null;
  }
}

final catalogNotifierProvider = StateNotifierProvider<CatalogNotifier, CatalogState>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return CatalogNotifier(prefs, ref);
});

final defaultLibraryCategoriesProvider = Provider<List<LibraryCategoryConfig>>((ref) {
  return ref.watch(catalogNotifierProvider).categories;
});

/// Returns catalog apps that are not yet installed in "My Apps".
final defaultLibraryProvider = Provider<List<LibraryAppRuntime>>((ref) {
  final catalog = ref.watch(catalogNotifierProvider);
  final appState = ref.watch(webAppNotifierProvider);

  final installedUrls = appState.apps.map((a) => _norm(a.url)).toSet();
  final installedIds = appState.apps.map((a) => a.id).toSet();

  return catalog.allApps.where((item) {
    final urls = {item.config.primaryUrl, item.metadata.resolvedUrl, ...item.config.mirrors}
        .map(_norm)
        .toSet();
    if (installedIds.contains(item.config.id)) return false;
    if (installedUrls.intersection(urls).isNotEmpty) return false;
    return true;
  }).toList();
});

String _norm(String url) => url.trim().toLowerCase().replaceFirst(RegExp(r'/$'), '');
