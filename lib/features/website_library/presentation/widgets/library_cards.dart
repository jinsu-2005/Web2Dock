import 'package:flutter/material.dart';
import '../../../../core/color_utils.dart';
import '../../../../core/widgets/app_icon_avatar.dart';
import '../../../website_app/domain/web_app.dart';
import '../../domain/library_models.dart';

/// Compact card for an installed WebApp (supports both grid and list layouts).
class InstalledAppCard extends StatelessWidget {
  final WebApp app;
  final bool isListMode;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  const InstalledAppCard({
    super.key,
    required this.app,
    required this.isListMode,
    required this.onTap,
    required this.onMenu,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final themeColor = parseHexColor(app.themeColorHex);

    if (isListMode) {
      return Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          onTap: onTap,
          onLongPress: onMenu,
          leading: AppIconAvatar(
            faviconUrl: app.faviconUrl,
            customIconPath: app.customIconPath,
            siteUrl: app.url,
            themeColor: themeColor,
            size: 44,
            borderRadius: 12,
            fallbackLabel: app.effectiveCardName,
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  app.effectiveDisplayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (app.isBiometricLocked)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(Icons.lock_outline_rounded, size: 15, color: scheme.primary),
                ),
              if (app.isIncognito)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(Icons.visibility_off_outlined, size: 15, color: scheme.tertiary),
                ),
              if (app.isFavorite)
                const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Icon(Icons.star_rounded, size: 16, color: Colors.amber),
                ),
            ],
          ),
          subtitle: Text(
            Uri.tryParse(app.url)?.host ?? app.url,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            tooltip: 'App options',
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: onMenu,
          ),
        ),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onMenu,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AppIconAvatar(
                      faviconUrl: app.faviconUrl,
                      customIconPath: app.customIconPath,
                      siteUrl: app.url,
                      themeColor: themeColor,
                      size: 52,
                      borderRadius: 14,
                      fallbackLabel: app.effectiveCardName,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      app.effectiveCardName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      Uri.tryParse(app.url)?.host.replaceFirst('www.', '') ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (app.isBiometricLocked || app.isIncognito || app.isFavorite)
                Positioned(
                  top: 0,
                  left: 0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (app.isFavorite)
                        const Icon(Icons.star_rounded, size: 15, color: Colors.amber),
                      if (app.isBiometricLocked)
                        Icon(Icons.lock_outline_rounded, size: 14, color: scheme.primary),
                      if (app.isIncognito)
                        Icon(Icons.visibility_off_outlined, size: 14, color: scheme.tertiary),
                    ],
                  ),
                ),
              Positioned(
                top: -6,
                right: -8,
                child: IconButton(
                  tooltip: 'App options',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  icon: Icon(Icons.more_vert_rounded, color: scheme.onSurfaceVariant),
                  onPressed: onMenu,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Verified catalog site card with live health status indicator and quick actions.
class CatalogAppCard extends StatelessWidget {
  final LibraryAppRuntime item;
  final bool isGridMode;
  final VoidCallback onInstall;
  final VoidCallback onPreview;
  final VoidCallback onPinShortcut;
  final VoidCallback? onOpenSchedule;

  const CatalogAppCard({
    super.key,
    required this.item,
    this.isGridMode = false,
    required this.onInstall,
    required this.onPreview,
    required this.onPinShortcut,
    this.onOpenSchedule,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final themeColor = parseHexColor(item.metadata.themeColorHex);
    final displayTitle = item.config.nameOverride ?? item.metadata.title;
    final favicon = item.config.faviconOverride ?? item.metadata.faviconUrl;
    final host = Uri.tryParse(item.metadata.resolvedUrl)?.host.replaceFirst('www.', '') ??
        item.metadata.resolvedUrl;

    final hasScheduleAction =
        item.config.scheduleUrl != null && onOpenSchedule != null;
    final visibleBadges = item.config.badges
        .where(
          (b) =>
              !hasScheduleAction ||
              (b.trim().toLowerCase() != 'schedule' &&
                  b.trim().toLowerCase() != 'schedules'),
        )
        .take(3)
        .toList();

    Widget buildOverflowMenu({double? iconSize}) {
      return PopupMenuButton<String>(
        tooltip: 'More catalog actions',
        iconSize: iconSize,
        padding: isGridMode ? EdgeInsets.zero : const EdgeInsets.all(8),
        onSelected: (action) {
          if (action == 'preview') onPreview();
          if (action == 'pin') onPinShortcut();
          if (action == 'install') onInstall();
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'preview',
            child: Text('Open Preview (Incognito)'),
          ),
          PopupMenuItem(
            value: 'install',
            child: Text('Add to My Apps'),
          ),
          PopupMenuItem(
            value: 'pin',
            child: Text('Add & Pin Shortcut'),
          ),
        ],
      );
    }

    void showCatalogGridActions() {
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheetCtx) {
          final sheetScheme = Theme.of(sheetCtx).colorScheme;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      AppIconAvatar(
                        faviconUrl: favicon,
                        siteUrl: item.metadata.resolvedUrl,
                        themeColor: themeColor,
                        size: 44,
                        borderRadius: 12,
                        fallbackLabel: displayTitle,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    displayTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _HealthDot(status: item.metadata.health),
                              ],
                            ),
                            Text(
                              item.config.description ?? host,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: sheetScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    leading: const Icon(Icons.visibility_outlined),
                    title: const Text(
                      'Open Preview',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      onPreview();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.add_circle_outline_rounded),
                    title: const Text(
                      'Add to My Apps',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      onInstall();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.add_to_home_screen_rounded),
                    title: const Text(
                      'Add & Pin Shortcut',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      onPinShortcut();
                    },
                  ),
                  if (hasScheduleAction)
                    ListTile(
                      leading: const Icon(Icons.calendar_today_rounded),
                      title: const Text(
                        'Open Schedule',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        onOpenSchedule?.call();
                      },
                    ),
                ],
              ),
            ),
          );
        },
      );
    }

    if (isGridMode) {
      return Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPreview,
          onLongPress: showCatalogGridActions,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AppIconAvatar(
                        faviconUrl: favicon,
                        siteUrl: item.metadata.resolvedUrl,
                        themeColor: themeColor,
                        size: 52,
                        borderRadius: 14,
                        fallbackLabel: displayTitle,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  child: _HealthDot(status: item.metadata.health),
                ),
                Positioned(
                  top: -2,
                  right: -2,
                  child: Tooltip(
                    message: 'Add to My Apps',
                    child: Material(
                      color: scheme.primaryContainer.withValues(alpha: 0.85),
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onInstall,
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: 26,
                          height: 26,
                          child: Icon(
                            Icons.add_rounded,
                            size: 16,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPreview,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              AppIconAvatar(
                faviconUrl: favicon,
                siteUrl: item.metadata.resolvedUrl,
                themeColor: themeColor,
                size: 46,
                borderRadius: 12,
                fallbackLabel: displayTitle,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _HealthDot(status: item.metadata.health),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.config.description ?? host,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (visibleBadges.isNotEmpty || hasScheduleAction) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (hasScheduleAction)
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: onOpenSchedule,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.calendar_today_rounded,
                                      size: 10,
                                      color: scheme.onPrimaryContainer,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Schedule',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.onPrimaryContainer,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          for (final badge in visibleBadges)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: scheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badge,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: onInstall,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: const Text('Add'),
              ),
              buildOverflowMenu(),
            ],
          ),
        ),
      ),
    );
  }
}

class _HealthDot extends StatelessWidget {
  final CatalogHealthStatus status;

  const _HealthDot({required this.status});

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      CatalogHealthStatus.healthy => (Colors.green, 'Online'),
      CatalogHealthStatus.redirected => (Colors.amber, 'Redirected to mirror'),
      CatalogHealthStatus.unreachable => (Colors.redAccent, 'Unreachable'),
      CatalogHealthStatus.checking => (Colors.blueAccent, 'Checking…'),
      CatalogHealthStatus.unknown => (Colors.transparent, ''),
    };

    if (status == CatalogHealthStatus.unknown) {
      return const SizedBox.shrink();
    }

    return Tooltip(
      message: label,
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
