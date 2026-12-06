import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/color_utils.dart';
import '../../../core/widgets/app_icon_avatar.dart';
import '../../../platform/shortcut_channel.dart';
import '../../settings/presentation/advanced_settings_screen.dart';
import '../../website_app/domain/web_app.dart';
import '../../website_app/presentation/web_app_provider.dart';
import '../domain/library_models.dart';
import '../domain/web_app_folder.dart';
import 'default_library_provider.dart';
import 'widgets/app_context_menu.dart';
import 'widgets/category_manager_sheet.dart';
import 'widgets/library_cards.dart';

/// Main home hub of Web2Dock: My Apps, folders, categories, unified search,
/// and the verified Website Catalog with on-demand health checking.
class WebsiteLibraryScreen extends ConsumerStatefulWidget {
  const WebsiteLibraryScreen({super.key});

  @override
  ConsumerState<WebsiteLibraryScreen> createState() =>
      _WebsiteLibraryScreenState();
}

class _WebsiteLibraryScreenState extends ConsumerState<WebsiteLibraryScreen> {
  final _searchCtrl = TextEditingController();
  bool _searchActive = false;
  bool _isListMode = false;
  String _searchQuery = '';
  String _selectedCategoryId = ''; // '' means All

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openAppMenu(WebApp app) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AppContextMenuSheet(app: app),
    );
  }

  void _openCategoryManager() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const CategoryManagerSheet(),
    );
  }

  Future<void> _showFolderDialog({WebAppFolder? existing}) async {
    final ctrl = TextEditingController(text: existing?.name ?? '');
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(existing == null ? 'New Folder' : 'Rename Folder'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Folder Name',
              hintText: 'e.g. Media or Work',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(existing == null ? 'Create' : 'Save'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      final name = ctrl.text.trim();
      if (name.isEmpty) return;

      final notifier = ref.read(webAppNotifierProvider.notifier);
      if (existing == null) {
        await notifier.addFolder(name);
      } else {
        await notifier.renameFolder(existing.id, name);
      }
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _confirmDeleteFolder(WebAppFolder folder) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${folder.name}"?'),
        content: const Text(
          'Apps inside this folder will be moved back to your main library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(webAppNotifierProvider.notifier).removeFolder(folder.id);
    }
  }

  Future<WebApp> _installCatalogApp(
    LibraryAppRuntime item, {
    bool showFeedback = true,
  }) async {
    final app = WebApp(
      id: item.config.id,
      url: item.metadata.resolvedUrl,
      name: item.config.nameOverride ?? item.metadata.title,
      faviconUrl: item.config.faviconOverride ?? item.metadata.faviconUrl,
      themeColorHex: item.metadata.themeColorHex,
      shieldEnabled: true,
      category: item.config.categoryId,
      lastUsed: DateTime.now(),
    );

    await ref.read(webAppNotifierProvider.notifier).addApp(app);

    if (showFeedback && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Added "${app.effectiveDisplayName}" to My Apps.'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => context.push('/session/${app.id}'),
          ),
        ),
      );
    }
    return app;
  }

  Future<void> _installAndPinCatalogApp(LibraryAppRuntime item) async {
    final app = await _installCatalogApp(item, showFeedback: false);
    final status = await ShortcutChannel.pinShortcut(
      appId: app.id,
      appName: app.effectiveCardName,
      themeColor: app.themeColorHex,
      faviconUrl: app.faviconUrl,
    );
    if (!mounted) return;
    if (status == 'SUCCESS') {
      await ref
          .read(webAppNotifierProvider.notifier)
          .markShortcutInstalled(app.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Added "${app.effectiveDisplayName}" and requested home screen shortcut.',
            ),
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added "${app.effectiveDisplayName}", but shortcut pinning returned: $status.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final libState = ref.watch(webAppNotifierProvider);
    final catalogState = ref.watch(catalogNotifierProvider);
    final availableCatalog = ref.watch(defaultLibraryProvider);

    final query = _searchQuery.trim().toLowerCase();
    final isFiltering = query.isNotEmpty || _selectedCategoryId.isNotEmpty;

    bool matchesApp(WebApp app) {
      if (_selectedCategoryId.isNotEmpty &&
          app.category != _selectedCategoryId) {
        return false;
      }
      if (query.isEmpty) return true;
      return app.effectiveDisplayName.toLowerCase().contains(query) ||
          app.effectiveCardName.toLowerCase().contains(query) ||
          app.url.toLowerCase().contains(query);
    }

    bool matchesCatalog(LibraryAppRuntime item) {
      if (_selectedCategoryId.isNotEmpty &&
          item.config.categoryId != _selectedCategoryId) {
        return false;
      }
      if (query.isEmpty) return true;
      final title = (item.config.nameOverride ?? item.metadata.title)
          .toLowerCase();
      return title.contains(query) ||
          item.metadata.resolvedUrl.toLowerCase().contains(query) ||
          item.config.badges.any((b) => b.toLowerCase().contains(query));
    }

    final filteredApps = isFiltering
        ? libState.apps.where(matchesApp).toList()
        : libState.rootApps;
    final filteredCatalog = availableCatalog.where(matchesCatalog).toList();
    final recents = libState.recentlyUsed;
    final favorites = libState.favorites;
    final folders = libState.sortedFolders;

    return Scaffold(
      appBar: AppBar(
        title: _searchActive
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search installed apps & catalog…',
                  border: InputBorder.none,
                ),
                onChanged: (v) => setState(() => _searchQuery = v),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'AppIcon.png',
                      width: 28,
                      height: 28,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.dock_rounded,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Web2Dock',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
        actions: [
          IconButton(
            tooltip: _searchActive ? 'Close search' : 'Search',
            icon: Icon(
              _searchActive ? Icons.close_rounded : Icons.search_rounded,
            ),
            onPressed: () {
              setState(() {
                _searchActive = !_searchActive;
                if (!_searchActive) {
                  _searchCtrl.clear();
                  _searchQuery = '';
                }
              });
            },
          ),
          IconButton(
            tooltip: _isListMode ? 'Grid view' : 'List view',
            icon: Icon(
              _isListMode
                  ? Icons.grid_view_rounded
                  : Icons.view_list_rounded,
            ),
            onPressed: () => setState(() => _isListMode = !_isListMode),
          ),
          IconButton(
            tooltip: 'New folder',
            icon: const Icon(Icons.create_new_folder_outlined),
            onPressed: () => _showFolderDialog(),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const AdvancedSettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/add'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Website'),
      ),
      body: CustomScrollView(
        slivers: [
          // ── Category Filter Chips ──────────────────────────────────────────
          SliverToBoxAdapter(
            child: SizedBox(
              height: 52,
              child: Row(
                children: [
                  Expanded(
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: const Text('All'),
                            selected: _selectedCategoryId.isEmpty,
                            onSelected: (_) =>
                                setState(() => _selectedCategoryId = ''),
                          ),
                        ),
                        for (final cat in libState.sortedCategories)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text('${cat.emoji} ${cat.name}'),
                              selected: _selectedCategoryId == cat.id,
                              onSelected: (_) => setState(() {
                                _selectedCategoryId =
                                    _selectedCategoryId == cat.id ? '' : cat.id;
                              }),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: IconButton.filledTonal(
                      tooltip: 'Manage categories',
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      onPressed: _openCategoryManager,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Quick Launch Strip (Favorites / Recently Used) ────────────────
          if (!isFiltering && (favorites.isNotEmpty || recents.isNotEmpty)) ...[
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: favorites.isNotEmpty ? 'Favorites' : 'Recently Used',
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: (favorites.isNotEmpty ? favorites : recents).length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (ctx, i) {
                    final app =
                        (favorites.isNotEmpty ? favorites : recents)[i];
                    return _QuickLaunchTile(
                      app: app,
                      onTap: () => context.push('/session/${app.id}'),
                      onLongPress: () => _openAppMenu(app),
                    );
                  },
                ),
              ),
            ),
          ],

          // ── Folders (when not actively filtering) ─────────────────────────
          if (!isFiltering && folders.isNotEmpty) ...[
            const SliverToBoxAdapter(child: _SectionHeader(title: 'Folders')),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.separated(
                itemCount: folders.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final folder = folders[i];
                  final appsInFolder = libState.appsInFolder(folder.id);
                  return _FolderTile(
                    folder: folder,
                    apps: appsInFolder,
                    onToggleExpand: () => ref
                        .read(webAppNotifierProvider.notifier)
                        .toggleFolderExpanded(folder.id),
                    onRename: () => _showFolderDialog(existing: folder),
                    onDelete: () => _confirmDeleteFolder(folder),
                    onLaunchApp: (app) => context.push('/session/${app.id}'),
                    onAppMenu: _openAppMenu,
                  );
                },
              ),
            ),
          ],

          // ── My Installed Apps ─────────────────────────────────────────────
          SliverToBoxAdapter(
            child: _SectionHeader(
              title: isFiltering ? 'Matching Apps' : 'My Apps',
              trailing: Text(
                '${filteredApps.length}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          if (filteredApps.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Icon(
                          isFiltering
                              ? Icons.search_off_rounded
                              : Icons.apps_outage_rounded,
                          size: 36,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          isFiltering
                              ? 'No installed apps match your filter.'
                              : 'No web apps installed yet.',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isFiltering
                              ? 'Try clearing your search or checking the catalog below.'
                              : 'Tap "Add Website" or pick a verified site from the catalog below.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else if (_isListMode)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.separated(
                itemCount: filteredApps.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final app = filteredApps[i];
                  return InstalledAppCard(
                    app: app,
                    isListMode: true,
                    onTap: () => context.push('/session/${app.id}'),
                    onMenu: () => _openAppMenu(app),
                  );
                },
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 150,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.92,
                ),
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) {
                    final app = filteredApps[i];
                    return InstalledAppCard(
                      app: app,
                      isListMode: false,
                      onTap: () => context.push('/session/${app.id}'),
                      onMenu: () => _openAppMenu(app),
                    );
                  },
                  childCount: filteredApps.length,
                ),
              ),
            ),

          // ── Verified Website Catalog ──────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verified Catalog',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          catalogState.isCheckingHealth
                              ? 'Checking ${catalogState.healthCheckedCount}/${catalogState.healthTotalCount} sites…'
                              : '${filteredCatalog.length} sites available to add or preview',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: catalogState.isCheckingHealth
                        ? null
                        : () => ref
                              .read(catalogNotifierProvider.notifier)
                              .runHealthCheck(),
                    icon: catalogState.isCheckingHealth
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.health_and_safety_outlined, size: 18),
                    label: Text(
                      catalogState.isCheckingHealth ? 'Checking' : 'Check Health',
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (catalogState.isLoading)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (filteredCatalog.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  isFiltering
                      ? 'No catalog websites match your current filter.'
                      : 'All catalog websites are already installed in My Apps.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            ..._buildCatalogSlivers(
              context,
              catalogState.categories,
              filteredCatalog,
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ],
      ),
    );
  }

  List<Widget> _buildCatalogSlivers(
    BuildContext context,
    List<LibraryCategoryConfig> categories,
    List<LibraryAppRuntime> apps,
  ) {
    final grouped = <String, List<LibraryAppRuntime>>{};
    for (final app in apps) {
      grouped.putIfAbsent(app.config.categoryId, () => []).add(app);
    }

    final categoryById = {for (final c in categories) c.id: c};
    final orderedIds = [
      for (final c in categories)
        if (grouped.containsKey(c.id)) c.id,
      for (final key in grouped.keys)
        if (!categoryById.containsKey(key)) key,
    ];

    final slivers = <Widget>[];
    for (final catId in orderedIds) {
      final cat = categoryById[catId];
      final items = grouped[catId]!;
      final heading = cat != null ? '${cat.emoji} ${cat.title}' : catId;

      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              heading,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ),
      );

      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (ctx, i) {
              final item = items[i];
              return CatalogAppCard(
                item: item,
                onInstall: () => _installCatalogApp(item),
                onPreview: () =>
                    context.push('/session/preview_${item.config.id}'),
                onPinShortcut: () => _installAndPinCatalogApp(item),
              );
            },
          ),
        ),
      );
    }
    return slivers;
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const _SectionHeader({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class _QuickLaunchTile extends StatelessWidget {
  final WebApp app;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _QuickLaunchTile({
    required this.app,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final themeColor = parseHexColor(app.themeColorHex);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIconAvatar(
              faviconUrl: app.faviconUrl,
              customIconPath: app.customIconPath,
              themeColor: themeColor,
              size: 48,
              borderRadius: 14,
              fallbackLabel: app.effectiveCardName,
            ),
            const SizedBox(height: 6),
            Text(
              app.effectiveCardName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  final WebAppFolder folder;
  final List<WebApp> apps;
  final VoidCallback onToggleExpand;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final ValueChanged<WebApp> onLaunchApp;
  final ValueChanged<WebApp> onAppMenu;

  const _FolderTile({
    required this.folder,
    required this.apps,
    required this.onToggleExpand,
    required this.onRename,
    required this.onDelete,
    required this.onLaunchApp,
    required this.onAppMenu,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            onTap: onToggleExpand,
            leading: Icon(
              folder.isExpanded
                  ? Icons.folder_open_rounded
                  : Icons.folder_rounded,
              color: scheme.primary,
            ),
            title: Text(
              folder.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('${apps.length} app${apps.length == 1 ? '' : 's'}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'rename') onRename();
                    if (v == 'delete') onDelete();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('Rename')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
                Icon(
                  folder.isExpanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                ),
              ],
            ),
          ),
          if (folder.isExpanded && apps.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                children: [
                  for (final app in apps)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: InstalledAppCard(
                        app: app,
                        isListMode: true,
                        onTap: () => onLaunchApp(app),
                        onMenu: () => onAppMenu(app),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
