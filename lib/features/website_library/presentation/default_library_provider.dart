import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/app_logger.dart';
import '../../settings/presentation/app_settings_provider.dart';
import '../../website_app/presentation/web_app_provider.dart';
import '../data/catalog_repository.dart';
import '../domain/library_models.dart';

class CatalogState {
  final List<LibraryCategoryConfig> categories;
  final List<LibraryAppRuntime> allApps;
  final int builtInAppCount;
  final bool isLoading;
  final bool isSyncingFeeds;
  final bool isCheckingHealth;
  final int healthCheckedCount;
  final int healthTotalCount;

  const CatalogState({
    this.categories = const [],
    this.allApps = const [],
    this.builtInAppCount = 0,
    this.isLoading = false,
    this.isSyncingFeeds = false,
    this.isCheckingHealth = false,
    this.healthCheckedCount = 0,
    this.healthTotalCount = 0,
  });

  CatalogState copyWith({
    List<LibraryCategoryConfig>? categories,
    List<LibraryAppRuntime>? allApps,
    int? builtInAppCount,
    bool? isLoading,
    bool? isSyncingFeeds,
    bool? isCheckingHealth,
    int? healthCheckedCount,
    int? healthTotalCount,
  }) {
    return CatalogState(
      categories: categories ?? this.categories,
      allApps: allApps ?? this.allApps,
      builtInAppCount: builtInAppCount ?? this.builtInAppCount,
      isLoading: isLoading ?? this.isLoading,
      isSyncingFeeds: isSyncingFeeds ?? this.isSyncingFeeds,
      isCheckingHealth: isCheckingHealth ?? this.isCheckingHealth,
      healthCheckedCount: healthCheckedCount ?? this.healthCheckedCount,
      healthTotalCount: healthTotalCount ?? this.healthTotalCount,
    );
  }
}

class HealthCheckSummary {
  final int total;
  final int online;
  final int redirected;
  final int unreachable;

  const HealthCheckSummary({
    required this.total,
    required this.online,
    required this.redirected,
    required this.unreachable,
  });
}

class CatalogActionOutcome {
  final bool success;
  final String message;
  final CatalogFeedSource? source;

  const CatalogActionOutcome({
    required this.success,
    required this.message,
    this.source,
  });
}

class CatalogNotifier extends StateNotifier<CatalogState> {
  final SharedPreferences _prefs;
  final Ref _ref;

  static const _cacheKey = 'web2dock_catalog_health_cache';

  CatalogNotifier(this._prefs, this._ref)
      : super(const CatalogState(isLoading: true)) {
    loadCatalog();
  }

  Map<String, LibraryAppMetadata> _readCache() {
    final raw = _prefs.getString(_cacheKey);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(
          k,
          LibraryAppMetadata.fromJson(Map<String, dynamic>.from(v as Map)),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeCache(Map<String, LibraryAppMetadata> cache) async {
    final encoded = cache.map((k, v) => MapEntry(k, v.toJson()));
    await _prefs.setString(_cacheKey, jsonEncode(encoded));
  }

  /// Loads built-in starter catalog (when enabled) + all enabled external
  /// catalog sources from instant local cache first, then fetches any remote
  /// sources that have not been cached yet.
  Future<void> loadCatalog({bool forceRefreshRemote = false}) async {
    state = state.copyWith(isLoading: true);
    final settings = _ref.read(appSettingsProvider);
    final builtIn = await CatalogRepository.loadBuiltInCatalog();

    final mergedCategories = <String, LibraryCategoryConfig>{};
    final mergedApps = <String, LibraryAppConfig>{};

    if (settings.showBuiltInCatalog) {
      for (final c in builtIn.categories) {
        mergedCategories[c.id] = c;
      }
      for (final a in builtIn.apps) {
        mergedApps[a.id] = a;
      }
    }

    // Load enabled external catalog sources (external feeds override built-in
    // entries on identical IDs or extend with new categories & apps)
    final sources = settings.catalogSources;
    for (final source in sources) {
      if (!source.enabled) continue;
      CatalogDocument? doc = CatalogRepository.loadCachedPayload(
        _prefs,
        source.id,
      );

      if (!source.isLocal && (doc == null || forceRefreshRemote)) {
        final fetched = await CatalogRepository.fetchCustomFeedDetailed(
          source.url,
          sourceId: source.id,
        );
        if (fetched.isSuccess && fetched.document != null) {
          doc = fetched.document!;
          await CatalogRepository.saveCachedPayload(_prefs, source.id, doc);
          await _ref.read(appSettingsProvider.notifier).upsertCatalogSource(
                source.copyWith(
                  name: doc.name,
                  url: fetched.normalizedUrl,
                  description: doc.description,
                  author: doc.author,
                  appCount: doc.apps.length,
                  categoryCount: doc.categories.length,
                  lastSyncedAt: DateTime.now(),
                  clearError: true,
                ),
              );
        } else if (fetched.error != null) {
          await _ref.read(appSettingsProvider.notifier).upsertCatalogSource(
                source.copyWith(lastError: fetched.error),
              );
        }
      }

      if (doc == null) continue;
      final baseSortOffset = mergedCategories.length;
      for (var i = 0; i < doc.categories.length; i++) {
        final cat = doc.categories[i];
        mergedCategories.putIfAbsent(
          cat.id,
          () => LibraryCategoryConfig(
            id: cat.id,
            title: cat.title,
            emoji: cat.emoji,
            sortOrder: baseSortOffset + cat.sortOrder,
          ),
        );
      }
      for (final app in doc.apps) {
        mergedApps[app.id] = app;
      }
    }

    final cache = _readCache();
    final runtimeApps = mergedApps.values.map((config) {
      final cached = cache[config.id];
      final initial = CatalogRepository.buildInitialMetadata(config);
      // Preserve cached health status only if the primary URL didn't change
      final meta = (cached != null && cached.resolvedUrl.isNotEmpty)
          ? cached.copyWith(
              title: config.nameOverride?.isNotEmpty == true
                  ? config.nameOverride!
                  : initial.title,
              faviconUrl: config.faviconOverride?.isNotEmpty == true
                  ? config.faviconOverride!
                  : initial.faviconUrl,
            )
          : initial;
      return LibraryAppRuntime(config: config, metadata: meta);
    }).toList()
      ..sort((a, b) => b.config.priority.compareTo(a.config.priority));

    final sortedCats = mergedCategories.values.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    if (mounted) {
      state = state.copyWith(
        categories: sortedCats,
        allApps: runtimeApps,
        builtInAppCount: builtIn.apps.length,
        isLoading: false,
      );
    }
  }

  /// Validates and fetches a remote catalog URL without saving it yet (used for
  /// deep-link confirmation dialogs and previewing feeds before subscribing).
  Future<CatalogFetchResult> previewRemoteFeed(String rawUrl) {
    return CatalogRepository.fetchCustomFeedDetailed(
      rawUrl,
      sourceId: 'preview',
    );
  }

  /// Fetches, validates, caches, and subscribes to a remote JSON catalog feed.
  Future<CatalogActionOutcome> addRemoteFeed(String rawUrl) async {
    final normalized = CatalogRepository.normalizeFeedUrl(rawUrl);
    if (normalized == null) {
      return const CatalogActionOutcome(
        success: false,
        message: 'Enter a valid http:// or https:// JSON URL.',
      );
    }

    final sourceId = 'url_${normalized.hashCode.toUnsigned(32)}';
    final res = await CatalogRepository.fetchCustomFeedDetailed(
      normalized,
      sourceId: sourceId,
    );
    if (!res.isSuccess || res.document == null) {
      return CatalogActionOutcome(
        success: false,
        message: res.error ?? 'Could not load catalog feed.',
      );
    }

    final doc = res.document!;
    final source = CatalogFeedSource(
      id: sourceId,
      name: doc.name,
      url: res.normalizedUrl,
      isLocal: false,
      enabled: true,
      description: doc.description,
      author: doc.author,
      appCount: doc.apps.length,
      categoryCount: doc.categories.length,
      lastSyncedAt: DateTime.now(),
    );

    await CatalogRepository.saveCachedPayload(_prefs, sourceId, doc);
    await _ref.read(appSettingsProvider.notifier).upsertCatalogSource(source);
    await loadCatalog();

    return CatalogActionOutcome(
      success: true,
      message:
          'Added "${doc.name}" (${doc.apps.length} ${doc.apps.length == 1 ? 'site' : 'sites'}).',
      source: source,
    );
  }

  /// Parses, validates, and saves a local JSON catalog (from file picker or pasted JSON).
  Future<CatalogActionOutcome> importLocalCatalogJson(
    String rawJson, {
    String? fallbackName,
  }) async {
    try {
      final sourceId = 'local_${DateTime.now().millisecondsSinceEpoch}';
      final parsed = CatalogRepository.parseAndValidateCatalogJson(
        rawJson,
        sourceFeed: sourceId,
        fallbackName: fallbackName,
      );
      final doc = parsed.document;
      final source = CatalogFeedSource(
        id: sourceId,
        name: doc.name,
        url: '',
        isLocal: true,
        enabled: true,
        description: doc.description,
        author: doc.author,
        appCount: doc.apps.length,
        categoryCount: doc.categories.length,
        lastSyncedAt: DateTime.now(),
      );

      await CatalogRepository.saveCachedPayload(_prefs, sourceId, doc);
      await _ref.read(appSettingsProvider.notifier).upsertCatalogSource(source);
      await loadCatalog();

      return CatalogActionOutcome(
        success: true,
        message:
            'Imported "${doc.name}" (${doc.apps.length} ${doc.apps.length == 1 ? 'site' : 'sites'}).',
        source: source,
      );
    } on FormatException catch (e) {
      return CatalogActionOutcome(success: false, message: e.message);
    } catch (e) {
      return CatalogActionOutcome(
        success: false,
        message: 'Invalid catalog JSON: $e',
      );
    }
  }

  Future<void> toggleFeed(String sourceId, bool enabled) async {
    final sources = _ref.read(appSettingsProvider).catalogSources;
    final match = sources.where((s) => s.id == sourceId).firstOrNull;
    if (match == null) return;
    await _ref
        .read(appSettingsProvider.notifier)
        .upsertCatalogSource(match.copyWith(enabled: enabled));
    await loadCatalog();
  }

  Future<void> setShowBuiltInCatalog(bool show) async {
    await _ref.read(appSettingsProvider.notifier).setShowBuiltInCatalog(show);
    await loadCatalog();
  }

  Future<CatalogActionOutcome> refreshFeed(String sourceId) async {
    final sources = _ref.read(appSettingsProvider).catalogSources;
    final match = sources.where((s) => s.id == sourceId).firstOrNull;
    if (match == null || match.isLocal) {
      return const CatalogActionOutcome(
        success: false,
        message: 'Local catalogs cannot be refreshed from network.',
      );
    }
    state = state.copyWith(isSyncingFeeds: true);
    try {
      final res = await CatalogRepository.fetchCustomFeedDetailed(
        match.url,
        sourceId: match.id,
      );
      if (res.isSuccess && res.document != null) {
        final doc = res.document!;
        await CatalogRepository.saveCachedPayload(_prefs, match.id, doc);
        final updated = match.copyWith(
          name: doc.name,
          url: res.normalizedUrl,
          description: doc.description,
          author: doc.author,
          appCount: doc.apps.length,
          categoryCount: doc.categories.length,
          lastSyncedAt: DateTime.now(),
          clearError: true,
        );
        await _ref
            .read(appSettingsProvider.notifier)
            .upsertCatalogSource(updated);
        await loadCatalog();
        return CatalogActionOutcome(
          success: true,
          message:
              'Updated "${doc.name}" (${doc.apps.length} ${doc.apps.length == 1 ? 'site' : 'sites'}).',
          source: updated,
        );
      } else {
        await _ref.read(appSettingsProvider.notifier).upsertCatalogSource(
              match.copyWith(lastError: res.error ?? 'Sync failed'),
            );
        return CatalogActionOutcome(
          success: false,
          message: res.error ?? 'Could not refresh catalog.',
        );
      }
    } finally {
      if (mounted) state = state.copyWith(isSyncingFeeds: false);
    }
  }

  Future<void> refreshAllRemoteFeeds() async {
    if (state.isSyncingFeeds) return;
    state = state.copyWith(isSyncingFeeds: true);
    try {
      await loadCatalog(forceRefreshRemote: true);
    } finally {
      if (mounted) state = state.copyWith(isSyncingFeeds: false);
    }
  }

  Future<void> removeFeed(String sourceId) async {
    await CatalogRepository.deleteCachedPayload(_prefs, sourceId);
    await _ref.read(appSettingsProvider.notifier).removeCatalogSource(sourceId);
    await loadCatalog();
  }

  CatalogDocument? loadSourceDocument(String sourceId) {
    return CatalogRepository.loadCachedPayload(_prefs, sourceId);
  }

  /// On-demand throttled catalog health validation using a shared streaming
  /// [http.Client] (max 6 concurrent requests) with automatic mirror failover.
  Future<HealthCheckSummary?> runHealthCheck() async {
    if (state.isCheckingHealth || state.allApps.isEmpty) return null;

    final apps = List<LibraryAppRuntime>.from(state.allApps);
    final cache = _readCache();
    final client = http.Client();
    state = state.copyWith(
      isCheckingHealth: true,
      healthCheckedCount: 0,
      healthTotalCount: apps.length,
    );

    try {
      const batchSize = 6;
      for (var i = 0; i < apps.length; i += batchSize) {
        final end = (i + batchSize).clamp(0, apps.length);
        final chunk = apps.sublist(i, end);

        final results = await Future.wait(
          chunk.map((item) async {
            final updated = await CatalogRepository.probeAppHealth(
              item.config,
              item.metadata,
              client: client,
            );
            return LibraryAppRuntime(config: item.config, metadata: updated);
          }),
        );

        for (var j = 0; j < results.length; j++) {
          apps[i + j] = results[j];
          cache[results[j].config.id] = results[j].metadata;
        }

        if (!mounted) return null;
        state = state.copyWith(
          allApps: List<LibraryAppRuntime>.from(apps),
          healthCheckedCount: end,
        );
      }
      await _writeCache(cache);

      var online = 0;
      var redirected = 0;
      var unreachable = 0;
      for (final item in apps) {
        switch (item.metadata.health) {
          case CatalogHealthStatus.healthy:
            online++;
          case CatalogHealthStatus.redirected:
            redirected++;
          case CatalogHealthStatus.unreachable:
            unreachable++;
          default:
            break;
        }
      }
      return HealthCheckSummary(
        total: apps.length,
        online: online,
        redirected: redirected,
        unreachable: unreachable,
      );
    } catch (e) {
      AppLogger.warn('CatalogNotifier', 'Health check interrupted', e);
      return null;
    } finally {
      client.close();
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

final catalogNotifierProvider =
    StateNotifierProvider<CatalogNotifier, CatalogState>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return CatalogNotifier(prefs, ref);
});

final defaultLibraryCategoriesProvider =
    Provider<List<LibraryCategoryConfig>>((ref) {
  return ref.watch(catalogNotifierProvider).categories;
});

/// Returns catalog apps that are not yet installed in "My Apps".
final defaultLibraryProvider = Provider<List<LibraryAppRuntime>>((ref) {
  final catalog = ref.watch(catalogNotifierProvider);
  final appState = ref.watch(webAppNotifierProvider);

  final installedUrls = appState.apps.map((a) => _norm(a.url)).toSet();
  final installedIds = appState.apps.map((a) => a.id).toSet();

  return catalog.allApps.where((item) {
    final urls = {
      item.config.primaryUrl,
      item.metadata.resolvedUrl,
      ...item.config.mirrors,
    }.map(_norm).toSet();
    if (installedIds.contains(item.config.id)) return false;
    if (installedUrls.intersection(urls).isNotEmpty) return false;
    return true;
  }).toList();
});

String _norm(String url) =>
    url.trim().toLowerCase().replaceFirst(RegExp(r'/$'), '');
