import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'permissions_provider.dart';

class WebsitePermissionsScreen extends ConsumerWidget {
  const WebsitePermissionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permissions = ref.watch(permissionsProvider);
    final notifier = ref.read(permissionsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Site Permissions',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const _Header('Defaults'),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < WebPermissionResources.all.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 60),
                  ListTile(
                    leading: Icon(
                      _iconFor(WebPermissionResources.all[i]),
                      color: scheme.primary,
                    ),
                    title: Text(
                      WebPermissionResources.all[i],
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: DropdownButton<PermissionState>(
                      value:
                          permissions.defaultPermissions[WebPermissionResources
                              .all[i]] ??
                          PermissionState.prompt,
                      underline: const SizedBox(),
                      items: const [
                        DropdownMenuItem(
                          value: PermissionState.prompt,
                          child: Text('Ask'),
                        ),
                        DropdownMenuItem(
                          value: PermissionState.granted,
                          child: Text('Allow'),
                        ),
                        DropdownMenuItem(
                          value: PermissionState.denied,
                          child: Text('Block'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          notifier.setDefaultPermission(
                            WebPermissionResources.all[i],
                            v,
                          );
                        }
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (permissions.sitePermissions.isNotEmpty) ...[
            const _Header('Per-Site'),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final siteEntry in permissions.sitePermissions.entries)
                    for (final permEntry in siteEntry.value.entries)
                      ListTile(
                        leading: Icon(
                          _iconFor(permEntry.key),
                          color: scheme.secondary,
                        ),
                        title: Text(
                          siteEntry.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          permEntry.key,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DropdownButton<PermissionState>(
                              value: permEntry.value,
                              underline: const SizedBox(),
                              items: const [
                                DropdownMenuItem(
                                  value: PermissionState.granted,
                                  child: Text('Allow'),
                                ),
                                DropdownMenuItem(
                                  value: PermissionState.denied,
                                  child: Text('Block'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  notifier.setSitePermission(
                                    siteEntry.key,
                                    permEntry.key,
                                    v,
                                  );
                                }
                              },
                            ),
                            IconButton(
                              tooltip: 'Reset',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: scheme.error,
                              ),
                              onPressed: () => notifier.removeSitePermission(
                                siteEntry.key,
                                permEntry.key,
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  IconData _iconFor(String resource) {
    switch (resource) {
      case WebPermissionResources.camera:
        return Icons.camera_alt_outlined;
      case WebPermissionResources.microphone:
        return Icons.mic_none_rounded;
      case WebPermissionResources.location:
        return Icons.location_on_outlined;
      default:
        return Icons.verified_user_outlined;
    }
  }
}

class _Header extends StatelessWidget {
  final String title;
  const _Header(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
