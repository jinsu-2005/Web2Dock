import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/color_utils.dart';
import '../../../../core/widgets/app_icon_avatar.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../platform/shortcut_channel.dart';
import '../../../../platform/storage_channel.dart';
import '../../../website_app/domain/web_app.dart';
import '../../../website_app/presentation/app_settings_sheet.dart';
import '../../../website_app/presentation/web_app_provider.dart';
import '../../../website_onboarding/presentation/edit_website_screen.dart';

/// Typed actions returned by [AppContextMenuSheet] so dialogs, routes, and
/// nested sheets always run on the caller's live BuildContext after the menu
/// finishes popping (preventing `_dependents.isEmpty` assertion errors).
enum AppMenuAction {
  launch,
  settings,
  customize,
  pinShortcut,
  moveToFolder,
  setCategory,
  share,
  uninstall,
}

/// Long-press / overflow action sheet for an installed WebApp.
class AppContextMenuSheet extends ConsumerWidget {
  final WebApp app;

  const AppContextMenuSheet({super.key, required this.app});

  /// Executes a selected [AppMenuAction] safely using the caller's live [hostContext].
  static Future<void> handleAction(
    BuildContext hostContext,
    WidgetRef ref,
    WebApp app,
    AppMenuAction action,
  ) async {
    if (!hostContext.mounted) return;
    final latest =
        ref.read(webAppNotifierProvider).apps.where((a) => a.id == app.id).firstOrNull ??
            app;

    switch (action) {
      case AppMenuAction.launch:
        hostContext.push('/session/${latest.id}');
      case AppMenuAction.settings:
        _openAppSettings(hostContext, ref, latest);
      case AppMenuAction.customize:
        await Navigator.of(hostContext).push(
          MaterialPageRoute(builder: (_) => EditWebsiteScreen(app: latest)),
        );
      case AppMenuAction.pinShortcut:
        await _pinShortcut(hostContext, ref, latest);
      case AppMenuAction.moveToFolder:
        await _showMoveToFolderDialog(hostContext, ref, latest);
      case AppMenuAction.setCategory:
        await _showSetCategoryDialog(hostContext, ref, latest);
      case AppMenuAction.share:
        await SharePlus.instance.share(
          ShareParams(
            uri: Uri.tryParse(latest.url),
            text: latest.url,
            subject: latest.effectiveDisplayName,
          ),
        );
      case AppMenuAction.uninstall:
        await _confirmUninstall(hostContext, ref, latest);
    }
  }

  static Future<void> _pinShortcut(
    BuildContext context,
    WidgetRef ref,
    WebApp target,
  ) async {
    final status = await ShortcutChannel.pinShortcut(
      appId: target.id,
      appName: target.effectiveCardName,
      themeColor: target.themeColorHex,
      faviconUrl: target.faviconUrl,
      customIconPath: target.customIconPath,
    );
    if (!context.mounted) return;
    if (status == 'SUCCESS') {
      await ref
          .read(webAppNotifierProvider.notifier)
          .markShortcutInstalled(target.id);
      if (context.mounted) {
        showAppToast(context, 'Pinned ${target.effectiveCardName}.');
      }
    } else {
      showAppToast(context, 'Could not pin shortcut ($status).');
    }
  }

  static Future<void> _showMoveToFolderDialog(
    BuildContext context,
    WidgetRef ref,
    WebApp target,
  ) async {
    final folders = ref.read(webAppNotifierProvider).sortedFolders;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Move to Folder'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, ''),
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.home_outlined),
              title: Text('Home Library (No Folder)'),
            ),
          ),
          for (final folder in folders)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, folder.id),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.folder_outlined),
                title: Text(folder.name),
                trailing: target.folderId == folder.id
                    ? const Icon(Icons.check_rounded, size: 18)
                    : null,
              ),
            ),
        ],
      ),
    );
    if (selected != null) {
      await ref
          .read(webAppNotifierProvider.notifier)
          .moveAppToFolder(target.id, selected);
    }
  }

  static Future<void> _showSetCategoryDialog(
    BuildContext context,
    WidgetRef ref,
    WebApp target,
  ) async {
    final categories = ref.read(webAppNotifierProvider).sortedCategories;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Assign Category'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, ''),
            child: const ListTile(
              dense: true,
              leading: Icon(Icons.clear_all_rounded),
              title: Text('None'),
            ),
          ),
          for (final cat in categories)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, cat.id),
              child: ListTile(
                dense: true,
                leading: Text(cat.emoji, style: const TextStyle(fontSize: 18)),
                title: Text(cat.name),
                trailing: target.category == cat.id
                    ? const Icon(Icons.check_rounded, size: 18)
                    : null,
              ),
            ),
        ],
      ),
    );
    if (selected != null) {
      await ref
          .read(webAppNotifierProvider.notifier)
          .setCategory(target.id, selected);
    }
  }

  static Future<void> _confirmUninstall(
    BuildContext context,
    WidgetRef ref,
    WebApp target,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Uninstall "${target.effectiveDisplayName}"?'),
        content: const Text(
          'This removes the app from Web2Dock and wipes its isolated cookies and storage.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Uninstall'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(webAppNotifierProvider.notifier).removeApp(target.id);
    }
  }

  static void _openAppSettings(
    BuildContext hostContext,
    WidgetRef ref,
    WebApp target,
  ) {
    final navigator = Navigator.of(hostContext);
    final messenger = ScaffoldMessenger.of(hostContext);
    showModalBottomSheet<void>(
      context: hostContext,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) => AppSettingsSheet(
        app: target,
        onUpdateApp: (updated) {
          ref.read(webAppNotifierProvider.notifier).updateApp(updated);
        },
        onCustomize: () {
          Navigator.pop(sheetCtx);
          navigator.push(
            MaterialPageRoute(builder: (_) => EditWebsiteScreen(app: target)),
          );
        },
        onPinShortcut: () async {
          Navigator.pop(sheetCtx);
          if (!hostContext.mounted) return;
          await _pinShortcut(hostContext, ref, target);
        },
        onClearData: () async {
          Navigator.pop(sheetCtx);
          final cleared = await StorageChannel.clearProfileData(target.id);
          showAppToastWithMessenger(
            messenger,
            cleared
                ? 'Cleared data for ${target.effectiveDisplayName}.'
                : 'Could not clear profile storage.',
          );
        },
        onUninstall: () async {
          Navigator.pop(sheetCtx);
          if (!hostContext.mounted) return;
          await _confirmUninstall(hostContext, ref, target);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest =
        ref.watch(webAppNotifierProvider).apps.where((a) => a.id == app.id).firstOrNull ??
            app;
    final scheme = Theme.of(context).colorScheme;
    final themeColor = parseHexColor(latest.themeColorHex);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: AppIconAvatar(
                faviconUrl: latest.faviconUrl,
                customIconPath: latest.customIconPath,
                themeColor: themeColor,
                size: 46,
                borderRadius: 12,
                fallbackLabel: latest.effectiveDisplayName,
              ),
              title: Text(
                latest.effectiveDisplayName,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                latest.url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: latest.isFavorite ? 'Remove favorite' : 'Add favorite',
                icon: Icon(
                  latest.isFavorite
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color:
                      latest.isFavorite ? Colors.amber : scheme.onSurfaceVariant,
                ),
                onPressed: () {
                  ref
                      .read(webAppNotifierProvider.notifier)
                      .toggleFavorite(latest.id);
                },
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.open_in_new_rounded),
              title: const Text('Launch App'),
              onTap: () => Navigator.pop(context, AppMenuAction.launch),
            ),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('App Settings & Overrides'),
              onTap: () => Navigator.pop(context, AppMenuAction.settings),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Customize Name, URL & Icon'),
              onTap: () => Navigator.pop(context, AppMenuAction.customize),
            ),
            ListTile(
              leading: const Icon(Icons.add_to_home_screen_rounded),
              title: const Text('Pin to Home Screen'),
              onTap: () => Navigator.pop(context, AppMenuAction.pinShortcut),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_rounded),
              title: const Text('Move to Folder'),
              onTap: () => Navigator.pop(context, AppMenuAction.moveToFolder),
            ),
            ListTile(
              leading: const Icon(Icons.category_outlined),
              title: const Text('Set Category'),
              onTap: () => Navigator.pop(context, AppMenuAction.setCategory),
            ),
            ListTile(
              leading: const Icon(Icons.share_rounded),
              title: const Text('Share URL'),
              onTap: () => Navigator.pop(context, AppMenuAction.share),
            ),
            const Divider(),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: scheme.error),
              title: Text(
                'Uninstall App',
                style: TextStyle(color: scheme.error),
              ),
              onTap: () => Navigator.pop(context, AppMenuAction.uninstall),
            ),
          ],
        ),
      ),
    );
  }
}
