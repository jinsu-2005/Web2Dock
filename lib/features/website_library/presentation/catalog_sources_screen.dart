import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/app_links.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../platform/system_channel.dart';
import '../../settings/presentation/app_settings_provider.dart';
import '../data/catalog_repository.dart';
import '../domain/library_models.dart';
import 'default_library_provider.dart';

/// Dedicated manager for Web2Dock's modular catalog sources:
/// - Toggle built-in starter catalog
/// - Subscribe to remote JSON catalog URLs (GitHub, Gist, or any HTTPS host)
/// - Import local `.json` catalog files or paste JSON
/// - Export a ready-to-host Catalog v2 template & share one-tap install links
class CatalogSourcesScreen extends ConsumerStatefulWidget {
  const CatalogSourcesScreen({super.key});

  @override
  ConsumerState<CatalogSourcesScreen> createState() =>
      _CatalogSourcesScreenState();
}

class _CatalogSourcesScreenState extends ConsumerState<CatalogSourcesScreen> {
  bool _isBusy = false;

  Future<void> _showAddUrlDialog() async {
    final ctrl = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Catalog URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Catalog JSON URL',
                hintText: 'https://github.com/user/repo/blob/main/catalog.json',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'GitHub and Gist links are automatically converted to raw JSON.',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Preview & Add'),
          ),
        ],
      ),
    );
    final rawUrl = ctrl.text.trim();
    Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    if (submitted != true || rawUrl.isEmpty || !mounted) return;

    await showConfirmExternalCatalogDialog(context, ref, rawUrl);
  }

  Future<void> _importJsonFile() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final picked = await SystemChannel.pickJsonFile();
      if (!mounted) return;
      if (picked == null) return;
      final fallbackName = picked.name.replaceFirst(RegExp(r'\.json$', caseSensitive: false), '');
      final outcome = await ref
          .read(catalogNotifierProvider.notifier)
          .importLocalCatalogJson(picked.content, fallbackName: fallbackName);
      if (mounted) {
        showAppToast(context, outcome.message);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _showPasteJsonDialog() async {
    final ctrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paste Catalog JSON'),
        content: TextField(
          controller: ctrl,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: '{"schemaVersion": 2, "name": "...", "apps": [...]}',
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
            child: const Text('Import'),
          ),
        ],
      ),
    );
    final raw = ctrl.text.trim();
    Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
    if (confirmed != true || raw.isEmpty || !mounted) return;

    final outcome = await ref
        .read(catalogNotifierProvider.notifier)
        .importLocalCatalogJson(raw);
    if (mounted) {
      showAppToast(context, outcome.message);
    }
  }

  Future<void> _exportTemplate() async {
    try {
      final templateJson = CatalogRepository.buildTemplateJson();
      final dir = await getTemporaryDirectory();
      final outFile = File('${dir.path}/web2dock_catalog_template.json');
      await outFile.writeAsString(templateJson);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(outFile.path, mimeType: 'application/json')],
          subject: 'Web2Dock Catalog Template (v2)',
        ),
      );
    } catch (_) {
      if (mounted) showAppToast(context, 'Could not export template.');
    }
  }

  Future<void> _exportSourceJson(CatalogFeedSource source) async {
    final doc = ref
        .read(catalogNotifierProvider.notifier)
        .loadSourceDocument(source.id);
    if (doc == null) {
      showAppToast(context, 'No cached JSON available yet.');
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final safeName = source.name
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final outFile = File(
        '${dir.path}/${safeName.isEmpty ? 'catalog' : safeName}.json',
      );
      await outFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(doc.toJson()),
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(outFile.path, mimeType: 'application/json')],
          subject: '${source.name} (Web2Dock Catalog)',
        ),
      );
    } catch (_) {
      if (mounted) showAppToast(context, 'Export failed.');
    }
  }

  Future<void> _showAddCatalogGuideSheet() async {
    final scheme = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'How to Add a Catalog',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            Text(
              'OPTION 1 · ONE-TAP (EASIEST)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 10),
            const _GuideStep(
              num: '1',
              title: 'Open the Web2Dock Catalog website',
              detail: 'jinsu-2005.github.io/web2dock-catalog',
            ),
            const SizedBox(height: 8),
            const _GuideStep(
              num: '2',
              title: 'Tap "Add to App" on the page',
              detail: 'Web2Dock opens automatically with the catalog ready.',
            ),
            const SizedBox(height: 8),
            const _GuideStep(
              num: '3',
              title: 'Tap "Add Catalog" — done!',
              detail: 'All sites appear right inside your Catalog.',
            ),
            const SizedBox(height: 16),
            Text(
              'OPTION 2 · COPY & PASTE URL',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 10),
            const _GuideStep(
              num: '1',
              title: 'Copy any catalog JSON link',
              detail: 'Copy the feed URL from the website or any GitHub/Gist repo.',
            ),
            const SizedBox(height: 8),
            const _GuideStep(
              num: '2',
              title: 'Tap "Add URL" and paste it here',
              detail: 'Tap Preview & Add, then confirm — catalog added!',
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      SystemChannel.openUrl(AppLinks.catalogDirectory);
                    },
                    icon: const Icon(Icons.public_rounded, size: 17),
                    label: const Text('Open Website'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showAddUrlDialog();
                    },
                    icon: const Icon(Icons.link_rounded, size: 17),
                    label: const Text('Add URL'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmRemove(CatalogFeedSource source) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove "${source.name}"?'),
        content: const Text(
          'Installed apps stay in My Apps; only this catalog source is removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(catalogNotifierProvider.notifier).removeFeed(source.id);
      if (mounted) showAppToast(context, 'Removed "${source.name}".');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final settings = ref.watch(appSettingsProvider);
    final catalogState = ref.watch(catalogNotifierProvider);
    final sources = settings.catalogSources;
    final hasRemoteSources = sources.any((s) => !s.isLocal);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Catalog Sources',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (hasRemoteSources)
            IconButton(
              tooltip: 'Sync all remote feeds',
              onPressed: catalogState.isSyncingFeeds
                  ? null
                  : () async {
                      await ref
                          .read(catalogNotifierProvider.notifier)
                          .refreshAllRemoteFeeds();
                      if (context.mounted) {
                        showAppToast(context, 'Synced external catalogs.');
                      }
                    },
              icon: catalogState.isSyncingFeeds
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync_rounded),
            ),
          IconButton(
            tooltip: 'How to add a catalog',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: _showAddCatalogGuideSheet,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
        children: [
          // ── Quick Integration Actions ──────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isBusy ? null : _showAddUrlDialog,
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text(
                    'Add URL',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _isBusy ? null : _importJsonFile,
                  icon: const Icon(Icons.file_open_outlined, size: 18),
                  label: const Text(
                    'Import File',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isBusy ? null : _showPasteJsonDialog,
                  icon: const Icon(Icons.content_paste_rounded, size: 17),
                  label: const Text('Paste JSON'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isBusy ? null : _exportTemplate,
                  icon: const Icon(Icons.code_rounded, size: 17),
                  label: const Text('Template'),
                ),
              ),
            ],
          ),

          // ── Built-in Starter Catalog (only shown if bundled catalog is non-empty)
          if (catalogState.builtInAppCount > 0) ...[
            const _SourceSectionLabel('Built-In'),
            Card(
              margin: EdgeInsets.zero,
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                secondary: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.verified_rounded,
                    color: Color(0xFF6366F1),
                    size: 19,
                  ),
                ),
                title: const Text(
                  'Web2Dock Built-In',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${_plural(catalogState.builtInAppCount, 'site', 'sites')} bundled',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                value: settings.showBuiltInCatalog,
                onChanged: (v) => ref
                    .read(catalogNotifierProvider.notifier)
                    .setShowBuiltInCatalog(v),
              ),
            ),
          ],

          // ── External Catalogs ──────────────────────────────────────────────
          _SourceSectionLabel(
            sources.isEmpty
                ? 'External Catalogs'
                : 'External Catalogs (${sources.length})',
          ),
          if (sources.isEmpty)
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.extension_outlined,
                          color: scheme.primary,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'No external catalogs yet',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Visit the Web2Dock Catalog website and tap "Add to App", or paste any catalog JSON URL.',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: () =>
                          SystemChannel.openUrl(AppLinks.catalogDirectory),
                      icon: const Icon(Icons.explore_outlined, size: 17),
                      label: const Text('Browse Catalog Website'),
                    ),
                  ],
                ),
              ),
            )
          else
            for (final source in sources) ...[
              _CatalogSourceCard(
                source: source,
                isSyncing: catalogState.isSyncingFeeds,
                onToggle: (v) => ref
                    .read(catalogNotifierProvider.notifier)
                    .toggleFeed(source.id, v),
                onRefresh: source.isLocal
                    ? null
                    : () async {
                        final outcome = await ref
                            .read(catalogNotifierProvider.notifier)
                            .refreshFeed(source.id);
                        if (context.mounted) {
                          showAppToast(context, outcome.message);
                        }
                      },
                onShareInstallLink: source.isLocal
                    ? null
                    : () async {
                        final link = CatalogRepository.buildInstallDeepLink(
                          source.url,
                        );
                        await Clipboard.setData(ClipboardData(text: link));
                        if (context.mounted) {
                          showAppToast(
                            context,
                            'Copied one-tap install link.',
                          );
                        }
                      },
                onExportJson: () => _exportSourceJson(source),
                onRemove: () => _confirmRemove(source),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

/// Fetches a preview of an external catalog URL and asks the user to confirm
/// before subscribing (used by both the Add URL dialog and `web2dock://catalog` deep links).
Future<bool> showConfirmExternalCatalogDialog(
  BuildContext context,
  WidgetRef ref,
  String rawUrl,
) async {
  // Show a lightweight loading dialog while fetching & validating the feed
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            SizedBox(width: 16),
            Expanded(child: Text('Validating catalog feed…')),
          ],
        ),
      ),
    ),
  );

  final preview = await ref
      .read(catalogNotifierProvider.notifier)
      .previewRemoteFeed(rawUrl);

  if (context.mounted) {
    Navigator.of(context, rootNavigator: true).pop();
  }
  if (!context.mounted) return false;

  if (!preview.isSuccess || preview.document == null) {
    showAppToast(
      context,
      preview.error ?? 'Invalid catalog feed.',
      duration: const Duration(milliseconds: 2800),
    );
    return false;
  }

  final doc = preview.document!;
  final host = Uri.tryParse(preview.normalizedUrl)?.host ?? preview.normalizedUrl;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return AlertDialog(
        title: const Text('Add External Catalog?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              doc.name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (doc.author.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                'By ${doc.author}',
                style: TextStyle(fontSize: 12.5, color: scheme.primary),
              ),
            ],
            if (doc.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                doc.description,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_plural(doc.apps.length, 'site', 'sites')} • ${_plural(doc.categories.length, 'category', 'categories')}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add Catalog'),
          ),
        ],
      );
    },
  );

  if (confirmed != true || !context.mounted) return false;
  final outcome = await ref
      .read(catalogNotifierProvider.notifier)
      .addRemoteFeed(preview.normalizedUrl);
  if (context.mounted) {
    showAppToast(context, outcome.message);
  }
  return outcome.success;
}

class _CatalogSourceCard extends StatelessWidget {
  final CatalogFeedSource source;
  final bool isSyncing;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onRefresh;
  final VoidCallback? onShareInstallLink;
  final VoidCallback onExportJson;
  final VoidCallback onRemove;

  const _CatalogSourceCard({
    required this.source,
    required this.isSyncing,
    required this.onToggle,
    required this.onRefresh,
    required this.onShareInstallLink,
    required this.onExportJson,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final host = source.isLocal
        ? 'Imported JSON file'
        : (Uri.tryParse(source.url)?.host ?? source.url);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: (source.isLocal
                            ? const Color(0xFF14B8A6)
                            : const Color(0xFFF59E0B))
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    source.isLocal
                        ? Icons.description_outlined
                        : Icons.rss_feed_rounded,
                    color: source.isLocal
                        ? const Color(0xFF14B8A6)
                        : const Color(0xFFF59E0B),
                    size: 19,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        source.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${_plural(source.appCount, 'site', 'sites')} • ${_plural(source.categoryCount, 'category', 'categories')} • $host',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(value: source.enabled, onChanged: onToggle),
              ],
            ),
            if (source.description.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                source.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
              ),
            ],
            if (source.lastError != null && source.lastError!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Last sync error: ${source.lastError}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.error,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                if (onRefresh != null)
                  TextButton.icon(
                    onPressed: isSyncing ? null : onRefresh,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Sync'),
                  ),
                if (onShareInstallLink != null)
                  TextButton.icon(
                    onPressed: onShareInstallLink,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.share_rounded, size: 15),
                    label: const Text('Link'),
                  ),
                TextButton.icon(
                  onPressed: onExportJson,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('JSON'),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Remove source',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: scheme.error,
                  ),
                  onPressed: onRemove,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _plural(int count, String singular, String plural) =>
    '$count ${count == 1 ? singular : plural}';

class _SourceSectionLabel extends StatelessWidget {
  final String text;

  const _SourceSectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _GuideStep extends StatelessWidget {
  final String num;
  final String title;
  final String detail;

  const _GuideStep({
    required this.num,
    required this.title,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: scheme.primaryContainer,
          child: Text(
            num,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
