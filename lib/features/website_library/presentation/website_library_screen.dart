import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/color_utils.dart';
import '../../../core/widgets/app_icon_avatar.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../platform/favicon_resolver.dart';
import '../../../platform/shortcut_channel.dart';
import '../../../platform/system_channel.dart';
import '../../settings/presentation/advanced_settings_screen.dart';
import '../../settings/presentation/app_settings_provider.dart';
import '../../website_app/domain/web_app.dart';
import '../../website_app/presentation/web_app_provider.dart';
import '../domain/library_models.dart';
import '../domain/web_app_folder.dart';
import 'catalog_sources_screen.dart';
import 'default_library_provider.dart';
import 'widgets/app_context_menu.dart';
import 'widgets/category_manager_sheet.dart';
import 'widgets/library_cards.dart';

/// Main home hub of Web2Dock: My Apps, folders, categories, unified search,
/// and the verified Website Catalog with on-demand health checks.
class WebsiteLibraryScreen extends ConsumerStatefulWidget {
  const WebsiteLibraryScreen({super.key});

  @override
  ConsumerState<WebsiteLibraryScreen> createState() =>
      _WebsiteLibraryScreenState();
}

class _WebsiteLibraryScreenState extends ConsumerState<WebsiteLibraryScreen> {
  final _searchCtrl = TextEditingController();
  bool _isListMode = false;
  bool _isCatalogGridMode = false;
  String _searchQuery = '';
  String _selectedCategoryId = ''; // '' means All
  String _selectedSourceId = ''; // '' means All catalog sources

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _launchApp(String appId, String url) {
    final host = Uri.tryParse(url)?.host;
    if (host != null && host.isNotEmpty) {
      SystemChannel.preResolveHost(host);
    }
    context.push('/session/$appId');
  }

  Future<void> _openAppMenu(WebApp app) async {
    final action = await showModalBottomSheet<AppMenuAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AppContextMenuSheet(app: app),
    );
    if (action == null || !mounted) return;
    await AppContextMenuSheet.handleAction(context, ref, app, action);
  }

  void _openCatalogSources() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CatalogSourcesScreen()),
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
              hintText: 'e.g. Media',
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
      Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    }
  }

  Future<void> _confirmDeleteFolder(WebAppFolder folder) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${folder.name}"?'),
        content: const Text('Apps inside stay installed in My Apps.'),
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
    bool askShortcut = true,
  }) async {
    final host = FaviconResolver.extractHost(
      item.config.faviconOverride ?? item.metadata.faviconUrl,
      siteUrl: item.metadata.resolvedUrl,
    );
    final resolvedFavicon = item.config.faviconOverride ??
        FaviconResolver.getCached(host) ??
        item.metadata.faviconUrl;
    final app = WebApp(
      id: item.config.id,
      url: item.metadata.resolvedUrl,
      name: item.config.nameOverride ?? item.metadata.title,
      faviconUrl: resolvedFavicon,
      themeColorHex: item.metadata.themeColorHex,
      shieldEnabled: true,
      category: item.config.categoryId,
      lastUsed: DateTime.now(),
    );

    await ref.read(webAppNotifierProvider.notifier).addApp(app);

    if (askShortcut && mounted) {
      final wantsShortcut = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              AppIconAvatar(
                faviconUrl: app.faviconUrl,
                siteUrl: app.url,
                themeColor: parseHexColor(app.themeColorHex),
                size: 32,
                borderRadius: 9,
                fallbackLabel: app.effectiveCardName,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Added ${app.effectiveDisplayName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: const Text(
            'Create a home screen shortcut for quick access?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not Now'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.add_to_home_screen_rounded, size: 17),
              label: const Text('Add Shortcut'),
            ),
          ],
        ),
      );
      if (!mounted) return app;
      if (wantsShortcut == true) {
        final status = await ShortcutChannel.pinShortcut(
          appId: app.id,
          appName: app.effectiveCardName,
          themeColor: app.themeColorHex,
          faviconUrl: app.faviconUrl,
        );
        if (!mounted) return app;
        if (status == 'SUCCESS') {
          await ref
              .read(webAppNotifierProvider.notifier)
              .markShortcutInstalled(app.id);
          if (mounted) {
            showAppToast(context, 'Pinned ${app.effectiveDisplayName}.');
          }
        } else {
          showAppToast(
            context,
            'Added ${app.effectiveDisplayName} (pin: $status).',
          );
        }
      } else {
        showAppToast(
          context,
          'Added ${app.effectiveDisplayName}.',
          actionLabel: 'Open',
          onAction: () => _launchApp(app.id, app.url),
        );
      }
    }
    return app;
  }

  Future<void> _installAndPinCatalogApp(LibraryAppRuntime item) async {
    final app = await _installCatalogApp(item, askShortcut: false);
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
        showAppToast(context, 'Pinned ${app.effectiveDisplayName}.');
      }
    } else {
      showAppToast(context, 'Added ${app.effectiveDisplayName} (pin: $status).');
    }
  }

  Future<void> _runCatalogHealthCheck() async {
    final summary = await ref
        .read(catalogNotifierProvider.notifier)
        .runHealthCheck();
    if (!mounted || summary == null) return;
    final parts = <String>['${summary.online} online'];
    if (summary.redirected > 0) parts.add('${summary.redirected} mirror');
    if (summary.unreachable > 0) parts.add('${summary.unreachable} offline');
    showAppToast(
      context,
      'Checked ${summary.total}: ${parts.join(', ')}.',
      duration: const Duration(milliseconds: 2800),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final libState = ref.watch(webAppNotifierProvider);
    final catalogState = ref.watch(catalogNotifierProvider);
    final availableCatalog = ref.watch(defaultLibraryProvider);
    final activeExternalSources = ref.watch(
      appSettingsProvider.select(
        (s) => s.catalogSources.where((src) => src.enabled).toList(),
      ),
    );
    final showBuiltIn = ref.watch(
      appSettingsProvider.select((s) => s.showBuiltInCatalog),
    );
    final effectiveSourceId =
        _selectedSourceId.isEmpty ||
            (_selectedSourceId == 'built-in' && showBuiltIn) ||
            activeExternalSources.any((s) => s.id == _selectedSourceId)
        ? _selectedSourceId
        : '';

    // Show only categories that currently contain at least 1 installed app or catalog item
    // (or are actively selected) so stale empty categories don't clutter the chip bar.
    final activeCategoryIds = <String>{
      for (final app in libState.apps)
        if (app.category.isNotEmpty) app.category,
      for (final item in availableCatalog)
        if (item.config.categoryId.isNotEmpty) item.config.categoryId,
      if (_selectedCategoryId.isNotEmpty) _selectedCategoryId,
    };

    final filterChips = <({String id, String label})>[];
    final seenChipIds = <String>{};
    // Catalog categories first in their defined order, then user categories with apps
    for (final cat in catalogState.categories) {
      if (activeCategoryIds.contains(cat.id) && seenChipIds.add(cat.id)) {
        filterChips.add((id: cat.id, label: cat.title));
      }
    }
    for (final cat in libState.sortedCategories) {
      if (activeCategoryIds.contains(cat.id) && seenChipIds.add(cat.id)) {
        filterChips.add((id: cat.id, label: cat.name));
      }
    }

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
      if (effectiveSourceId.isNotEmpty &&
          item.config.sourceFeed != effectiveSourceId) {
        return false;
      }
      if (_selectedCategoryId.isNotEmpty &&
          item.config.categoryId != _selectedCategoryId) {
        return false;
      }
      if (query.isEmpty) return true;
      final title = (item.config.nameOverride ?? item.metadata.title)
          .toLowerCase();
      final desc = (item.config.description ?? '').toLowerCase();
      return title.contains(query) ||
          desc.contains(query) ||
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

    // Avoid duplicating the same 1-3 apps right above My Apps
    final showQuickStrip =
        !isFiltering &&
        (favorites.isNotEmpty || (recents.isNotEmpty && libState.apps.length >= 4));

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          cacheExtent: 600,
          slivers: [
            // ── Clean Brand Header (+ Add pill, no overlapping FAB) ──────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Row(
                  children: [
                    const Web2DockLogo(size: 40, borderRadius: 11),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Web2Dock',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Settings',
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AdvancedSettingsScreen(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 4),
                    FilledButton.icon(
                      onPressed: () => context.push('/add'),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text(
                        'Add',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Always-Visible Compact Search Bar ────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search apps & catalog…',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: scheme.surfaceContainerHigh,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),

            // ── Clean Text Category Chips + Pinned Manage Button ─────────────
            SliverToBoxAdapter(
              child: SizedBox(
                height: 46,
                child: Row(
                  children: [
                    Expanded(
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              showCheckmark: false,
                              label: const Text(
                                'All',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              selected: _selectedCategoryId.isEmpty,
                              onSelected: (_) =>
                                  setState(() => _selectedCategoryId = ''),
                            ),
                          ),
                          for (final chip in filterChips)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                showCheckmark: false,
                                label: Text(
                                  chip.label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                selected: _selectedCategoryId == chip.id,
                                onSelected: (_) => setState(() {
                                  _selectedCategoryId =
                                      _selectedCategoryId == chip.id
                                          ? ''
                                          : chip.id;
                                }),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.only(left: 4, right: 12),
                      child: IconButton.filledTonal(
                        tooltip: 'Manage categories',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.edit_note_rounded, size: 20),
                        onPressed: _openCategoryManager,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Favorites / Recently Used (only when helpful) ────────────────
            if (showQuickStrip) ...[
              SliverToBoxAdapter(
                child: _SectionHeader(
                  title: favorites.isNotEmpty ? 'Favorites' : 'Recent',
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 84,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount:
                        (favorites.isNotEmpty ? favorites : recents).length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (ctx, i) {
                      final app =
                          (favorites.isNotEmpty ? favorites : recents)[i];
                      return _QuickLaunchTile(
                        app: app,
                        onTap: () => _launchApp(app.id, app.url),
                        onLongPress: () => _openAppMenu(app),
                      );
                    },
                  ),
                ),
              ),
            ],

            // ── Folders ──────────────────────────────────────────────────────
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
                      onLaunchApp: (app) => _launchApp(app.id, app.url),
                      onAppMenu: _openAppMenu,
                    );
                  },
                ),
              ),
            ],

            // ── My Apps Header with View Toggle & New Folder ─────────────────
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: isFiltering ? 'Matching Apps' : 'My Apps',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'New folder',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.create_new_folder_outlined,
                        size: 20,
                      ),
                      onPressed: () => _showFolderDialog(),
                    ),
                    IconButton(
                      tooltip: _isListMode ? 'Grid view' : 'List view',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        _isListMode
                            ? Icons.grid_view_rounded
                            : Icons.view_list_rounded,
                        size: 20,
                      ),
                      onPressed: () =>
                          setState(() => _isListMode = !_isListMode),
                    ),
                  ],
                ),
              ),
            ),
            if (filteredApps.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          Icon(
                            isFiltering
                                ? Icons.search_off_rounded
                                : Icons.apps_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              isFiltering
                                  ? 'No matching apps.'
                                  : 'Tap + Add or pick a site below.',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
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
                      onTap: () => _launchApp(app.id, app.url),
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
                    maxCrossAxisExtent: 140,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.9,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (ctx, i) {
                      final app = filteredApps[i];
                      return InstalledAppCard(
                        app: app,
                        isListMode: false,
                        onTap: () => _launchApp(app.id, app.url),
                        onMenu: () => _openAppMenu(app),
                      );
                    },
                    childCount: filteredApps.length,
                  ),
                ),
              ),

            // ── Catalog Section ──────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Text(
                            'Catalog',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            catalogState.isCheckingHealth
                                ? '${catalogState.healthCheckedCount}/${catalogState.healthTotalCount}'
                                : '${filteredCatalog.length}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _openCatalogSources,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.extension_outlined, size: 17),
                      label: Text(
                        activeExternalSources.isNotEmpty
                            ? 'Sources (${activeExternalSources.length})'
                            : 'Sources',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton.icon(
                      onPressed:
                          catalogState.isCheckingHealth ||
                              catalogState.allApps.isEmpty
                          ? null
                          : _runCatalogHealthCheck,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: catalogState.isCheckingHealth
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.health_and_safety_outlined, size: 17),
                      label: Text(
                        catalogState.isCheckingHealth ? 'Checking' : 'Check',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      tooltip: _isCatalogGridMode
                          ? 'Catalog list view'
                          : 'Catalog grid view',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        _isCatalogGridMode
                            ? Icons.view_list_rounded
                            : Icons.grid_view_rounded,
                        size: 20,
                      ),
                      onPressed: () => setState(
                        () => _isCatalogGridMode = !_isCatalogGridMode,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Source Filter Bar (only when 2+ catalog sources are active) ──
            if (activeExternalSources.length > 1 ||
                (activeExternalSources.isNotEmpty &&
                    showBuiltIn &&
                    catalogState.builtInAppCount > 0))
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          label: const Text('All Sources'),
                          selected: effectiveSourceId.isEmpty,
                          onSelected: (_) =>
                              setState(() => _selectedSourceId = ''),
                        ),
                      ),
                      if (showBuiltIn && catalogState.builtInAppCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            label: const Text('Starter'),
                            selected: effectiveSourceId == 'built-in',
                            onSelected: (_) =>
                                setState(() => _selectedSourceId = 'built-in'),
                          ),
                        ),
                      for (final src in activeExternalSources)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            label: Text(src.name),
                            selected: effectiveSourceId == src.id,
                            onSelected: (_) =>
                                setState(() => _selectedSourceId = src.id),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Icon(
                            isFiltering
                                ? Icons.search_off_rounded
                                : Icons.extension_outlined,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              isFiltering
                                  ? 'No matching catalog sites.'
                                  : catalogState.allApps.isEmpty
                                      ? 'No catalog connected yet. Import a custom JSON catalog or tap + Add for any site.'
                                      : 'All catalog sites are installed.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (!isFiltering && catalogState.allApps.isEmpty) ...[
                            const SizedBox(width: 12),
                            FilledButton.tonal(
                              onPressed: _openCatalogSources,
                              child: const Text('Add'),
                            ),
                          ],
                        ],
                      ),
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

            const SliverToBoxAdapter(child: SizedBox(height: 36)),
          ],
        ),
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
      final heading = cat != null ? cat.title : catId;

      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Text(
                  heading.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '• ${items.length}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      if (_isCatalogGridMode) {
        slivers.add(
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 140,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 116,
              ),
              delegate: SliverChildBuilderDelegate((ctx, i) {
                final item = items[i];
                return CatalogAppCard(
                  item: item,
                  isGridMode: true,
                  onInstall: () => _installCatalogApp(item),
                  onPreview: () => _launchApp(
                    'preview_${item.config.id}',
                    item.metadata.resolvedUrl,
                  ),
                  onOpenSchedule: item.config.scheduleUrl != null
                      ? () => _launchApp(
                            'preview_schedule_${item.config.id}',
                            item.config.scheduleUrl!,
                          )
                      : null,
                  onPinShortcut: () => _installAndPinCatalogApp(item),
                );
              }, childCount: items.length),
            ),
          ),
        );
      } else {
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
                  isGridMode: false,
                  onInstall: () => _installCatalogApp(item),
                  onPreview: () => _launchApp(
                    'preview_${item.config.id}',
                    item.metadata.resolvedUrl,
                  ),
                  onOpenSchedule: item.config.scheduleUrl != null
                      ? () => _launchApp(
                            'preview_schedule_${item.config.id}',
                            item.config.scheduleUrl!,
                          )
                      : null,
                  onPinShortcut: () => _installAndPinCatalogApp(item),
                );
              },
            ),
          ),
        );
      }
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
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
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
              siteUrl: app.url,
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
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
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
            subtitle: Text(
              '${apps.length} app${apps.length == 1 ? '' : 's'}',
              style: const TextStyle(fontSize: 11.5),
            ),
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
