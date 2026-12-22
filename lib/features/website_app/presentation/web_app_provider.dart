import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/app_logger.dart';
import '../../../platform/shortcut_channel.dart';
import '../../../platform/storage_channel.dart';
import '../domain/web_app.dart';
import '../../website_library/domain/web_app_category.dart';
import '../../website_library/domain/web_app_folder.dart';

class WebAppLibraryState {
  final List<WebApp> apps;
  final List<WebAppFolder> folders;
  final List<WebAppCategory> categories;

  const WebAppLibraryState({
    required this.apps,
    this.folders = const [],
    this.categories = const [],
  });

  WebAppLibraryState copyWith({
    List<WebApp>? apps,
    List<WebAppFolder>? folders,
    List<WebAppCategory>? categories,
  }) {
    return WebAppLibraryState(
      apps: apps ?? this.apps,
      folders: folders ?? this.folders,
      categories: categories ?? this.categories,
    );
  }

  List<WebApp> get favorites => apps.where((a) => a.isFavorite).toList();

  List<WebApp> get recentlyUsed {
    final withLastUsed = apps.where((a) => a.lastUsed != null).toList()
      ..sort((a, b) => b.lastUsed!.compareTo(a.lastUsed!));
    return withLastUsed.take(8).toList();
  }

  List<WebApp> appsInFolder(String folderId) {
    return apps.where((a) => a.folderId == folderId).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  List<WebApp> get rootApps {
    return apps.where((a) => a.folderId.isEmpty).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  List<WebAppFolder> get sortedFolders =>
      [...folders]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  List<WebAppCategory> get sortedCategories =>
      [...categories]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
}

class WebAppNotifier extends StateNotifier<WebAppLibraryState> {
  final SharedPreferences _prefs;

  WebAppNotifier(this._prefs) : super(const WebAppLibraryState(apps: [])) {
    _loadApps();
  }

  static const String _keyApps = 'web2dock_web_apps';
  static const String _keyFolders = 'web2dock_folders';
  static const String _keyCategories = 'web2dock_categories';

  static const String _legacyKeyApps = 'streamnest_web_apps';
  static const String _legacyKeyFolders = 'webnest_folders';
  static const String _legacyKeyCategories = 'webnest_categories';

  void _loadApps() {
    final appsJson = _prefs.getString(_keyApps) ?? _prefs.getString(_legacyKeyApps);
    final foldersJson = _prefs.getString(_keyFolders) ?? _prefs.getString(_legacyKeyFolders);
    final categoriesJson =
        _prefs.getString(_keyCategories) ?? _prefs.getString(_legacyKeyCategories);

    final categories = _loadAndMergeCategories(categoriesJson);
    final nameToId = <String, String>{
      'featured anime': 'anime',
      'indian anime & cartoons': 'anime',
      'english movies & tv shows': 'streaming',
      'tamil movies': 'streaming',
      'k-dramas': 'streaming',
      'manga': 'manga',
      'cartoons': 'streaming',
      'general & tools': 'general',
      for (final c in categories) c.name.toLowerCase(): c.id,
    };

    var apps = <WebApp>[];
    if (appsJson != null) {
      try {
        final decoded = json.decode(appsJson) as List<dynamic>;
        apps = decoded.whereType<Map<String, dynamic>>().map((item) {
          final parsed = WebApp.fromJson(item);
          // Migrate legacy apps that stored category display name instead of category ID
          if (parsed.category.isNotEmpty &&
              !categories.any((c) => c.id == parsed.category)) {
            final mappedId = nameToId[parsed.category.toLowerCase()];
            if (mappedId != null) {
              return parsed.copyWith(category: mappedId);
            }
          }
          return parsed;
        }).toList();
      } catch (e) {
        AppLogger.warn('WebAppNotifier', 'Failed to decode apps', e);
        apps = [];
      }
    }

    final folders = foldersJson != null ? WebAppFolder.listFromJson(foldersJson) : <WebAppFolder>[];

    state = WebAppLibraryState(apps: apps, folders: folders, categories: categories);

    // Persist migrated keys once
    if (!_prefs.containsKey(_keyApps) && apps.isNotEmpty) {
      _saveApps();
    }
    if (!_prefs.containsKey(_keyCategories)) {
      _saveCategories();
    }
  }

  List<WebAppCategory> _loadAndMergeCategories(String? raw) {
    if (raw == null) return List<WebAppCategory>.from(WebAppCategory.defaults);
    final parsed = WebAppCategory.listFromJson(raw);
    if (parsed.isEmpty) return List<WebAppCategory>.from(WebAppCategory.defaults);

    final defaultIds = WebAppCategory.defaults.map((c) => c.id).toSet();
    final merged = <WebAppCategory>[];
    for (final def in WebAppCategory.defaults) {
      final existing = parsed.where((c) => c.id == def.id).firstOrNull;
      merged.add(existing ?? def);
    }
    for (final custom in parsed) {
      if (!defaultIds.contains(custom.id)) {
        merged.add(custom);
      }
    }
    for (var i = 0; i < merged.length; i++) {
      merged[i] = merged[i].copyWith(sortOrder: i);
    }
    return merged;
  }

  Future<void> _saveApps() async {
    final listJson = state.apps.map((a) => a.toJson()).toList();
    await _prefs.setString(_keyApps, json.encode(listJson));
  }

  Future<void> _saveFolders() async {
    await _prefs.setString(_keyFolders, WebAppFolder.listToJson(state.folders));
  }

  Future<void> _saveCategories() async {
    await _prefs.setString(_keyCategories, WebAppCategory.listToJson(state.categories));
  }

  // ── App API ───────────────────────────────────────────────────────────────

  Future<void> addApp(WebApp app) async {
    final sortOrder = state.apps.length;
    state = state.copyWith(apps: [...state.apps, app.copyWith(sortOrder: sortOrder)]);
    await _saveApps();
  }

  /// Removes a WebApp and properly cleans up its isolated WebKit profile,
  /// Android pinned shortcut, and custom icon file on disk.
  Future<void> removeApp(String id) async {
    final target = findById(id);
    state = state.copyWith(apps: state.apps.where((a) => a.id != id).toList());
    await _saveApps();

    // Clean up native profile, shortcut, and orphaned custom icon file
    await StorageChannel.deleteProfile(id);
    await ShortcutChannel.disableShortcut(id);
    if (target != null && target.customIconPath.isNotEmpty) {
      try {
        final iconFile = File(target.customIconPath);
        if (await iconFile.exists()) {
          await iconFile.delete();
        }
      } catch (e) {
        AppLogger.warn('WebAppNotifier', 'Could not delete old custom icon', e);
      }
    }
  }

  Future<void> updateApp(WebApp updated) async {
    final previous = findById(updated.id);
    state = state.copyWith(
      apps: state.apps.map((a) => a.id == updated.id ? updated : a).toList(),
    );
    await _saveApps();

    // Delete replaced custom icon file so private storage never leaks
    if (previous != null &&
        previous.customIconPath.isNotEmpty &&
        previous.customIconPath != updated.customIconPath) {
      try {
        final oldFile = File(previous.customIconPath);
        if (await oldFile.exists()) await oldFile.delete();
      } catch (_) {}
    }
  }

  Future<void> recordLaunch(String id) async {
    final app = findById(id);
    if (app == null) return;
    await updateApp(app.copyWith(lastUsed: DateTime.now()));
  }

  Future<void> toggleFavorite(String id) async {
    final app = findById(id);
    if (app == null) return;
    await updateApp(app.copyWith(isFavorite: !app.isFavorite));
  }

  Future<void> markShortcutInstalled(String id) async {
    final app = findById(id);
    if (app == null) return;
    await updateApp(app.copyWith(shortcutInstalled: true));
  }

  WebApp? findById(String id) {
    for (final app in state.apps) {
      if (app.id == id) return app;
    }
    return null;
  }

  Future<void> reorderApps(List<String> orderedIds) async {
    final idToApp = {for (final a in state.apps) a.id: a};
    final reordered = <WebApp>[];
    for (var i = 0; i < orderedIds.length; i++) {
      final app = idToApp[orderedIds[i]];
      if (app != null) reordered.add(app.copyWith(sortOrder: i));
    }
    for (final app in state.apps) {
      if (!orderedIds.contains(app.id)) {
        reordered.add(app.copyWith(sortOrder: reordered.length));
      }
    }
    state = state.copyWith(apps: reordered);
    await _saveApps();
  }

  Future<void> moveAppToFolder(String appId, String folderId) async {
    final app = findById(appId);
    if (app == null) return;
    await updateApp(app.copyWith(folderId: folderId));
  }

  Future<void> setCategory(String appId, String categoryId) async {
    final app = findById(appId);
    if (app == null) return;
    await updateApp(app.copyWith(category: categoryId));
  }

  Future<void> addAppWhitelistedHost(String appId, String host) async {
    final app = findById(appId);
    final normalized = host.trim().toLowerCase();
    if (app == null || normalized.isEmpty || app.whitelistedHosts.contains(normalized)) return;
    await updateApp(app.copyWith(whitelistedHosts: [...app.whitelistedHosts, normalized]));
  }

  Future<void> removeAppWhitelistedHost(String appId, String host) async {
    final app = findById(appId);
    final normalized = host.trim().toLowerCase();
    if (app == null) return;
    await updateApp(
      app.copyWith(
        whitelistedHosts: app.whitelistedHosts.where((h) => h != normalized).toList(),
      ),
    );
  }

  // ── Folder API ────────────────────────────────────────────────────────────

  Future<WebAppFolder> addFolder(String name) async {
    final folder = WebAppFolder(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name.trim(),
      sortOrder: state.folders.length,
    );
    state = state.copyWith(folders: [...state.folders, folder]);
    await _saveFolders();
    return folder;
  }

  Future<void> renameFolder(String id, String newName) async {
    state = state.copyWith(
      folders: state.folders
          .map((f) => f.id == id ? f.copyWith(name: newName.trim()) : f)
          .toList(),
    );
    await _saveFolders();
  }

  Future<void> removeFolder(String id) async {
    final updatedApps = state.apps
        .map((a) => a.folderId == id ? a.copyWith(folderId: '') : a)
        .toList();
    state = state.copyWith(
      apps: updatedApps,
      folders: state.folders.where((f) => f.id != id).toList(),
    );
    await _saveApps();
    await _saveFolders();
  }

  Future<void> toggleFolderExpanded(String id) async {
    state = state.copyWith(
      folders: state.folders
          .map((f) => f.id == id ? f.copyWith(isExpanded: !f.isExpanded) : f)
          .toList(),
    );
  }

  // ── Category API (ID-safe!) ───────────────────────────────────────────────

  Future<WebAppCategory> addCategory(String name, String emoji) async {
    final category = WebAppCategory(
      id: 'cat_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      emoji: emoji.trim().isEmpty ? '📁' : emoji.trim(),
      sortOrder: state.categories.length,
    );
    state = state.copyWith(categories: [...state.categories, category]);
    await _saveCategories();
    return category;
  }

  Future<void> renameCategory(String id, String newName, String newEmoji) async {
    // Capture old name BEFORE mutating state (fixes v1 bug where oldCategory was read after update!)
    final oldCategory = state.categories.where((c) => c.id == id).firstOrNull;
    if (oldCategory == null) return;

    final updatedCategories = state.categories
        .map(
          (c) => c.id == id
              ? c.copyWith(
                  name: newName.trim(),
                  emoji: newEmoji.trim().isEmpty ? c.emoji : newEmoji.trim(),
                )
              : c,
        )
        .toList();

    // Ensure any legacy app referencing the old display name is migrated to ID
    final updatedApps = state.apps
        .map((a) => a.category == oldCategory.name ? a.copyWith(category: id) : a)
        .toList();

    state = state.copyWith(categories: updatedCategories, apps: updatedApps);
    await _saveCategories();
    await _saveApps();
  }

  Future<void> removeCategory(String id) async {
    final oldCategory = state.categories.where((c) => c.id == id).firstOrNull;
    final updatedApps = state.apps
        .map(
          (a) => (a.category == id || (oldCategory != null && a.category == oldCategory.name))
              ? a.copyWith(category: '')
              : a,
        )
        .toList();
    state = state.copyWith(
      apps: updatedApps,
      categories: state.categories.where((c) => c.id != id).toList(),
    );
    await _saveApps();
    await _saveCategories();
  }

  /// Bulk replace state (used by Backup & Restore import).
  Future<void> restoreLibrary({
    required List<WebApp> apps,
    required List<WebAppFolder> folders,
    required List<WebAppCategory> categories,
  }) async {
    state = WebAppLibraryState(
      apps: apps,
      folders: folders,
      categories: categories.isEmpty ? WebAppCategory.defaults : categories,
    );
    await _saveApps();
    await _saveFolders();
    await _saveCategories();
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('Initialize sharedPreferencesProvider in main.dart');
});

final webAppNotifierProvider =
    StateNotifierProvider<WebAppNotifier, WebAppLibraryState>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return WebAppNotifier(prefs);
});
