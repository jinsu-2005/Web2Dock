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
      appBar: AppBar(title: const Text('Website Permissions')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Text(
              'Default site permissions and saved per-origin decisions. '
              'Android system permissions are requested on demand when a website asks.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
          const _Header('Default Permissions'),
          for (final resource in WebPermissionResources.all)
            ListTile(
              leading: Icon(_iconFor(resource), color: scheme.primary),
              title: Text(resource),
              trailing: DropdownButton<PermissionState>(
                value: permissions.defaultPermissions[resource] ?? PermissionState.prompt,
                underline: const SizedBox(),
                items: const [
                  DropdownMenuItem(value: PermissionState.prompt, child: Text('Ask First')),
                  DropdownMenuItem(value: PermissionState.granted, child: Text('Allow')),
                  DropdownMenuItem(value: PermissionState.denied, child: Text('Block')),
                ],
                onChanged: (v) {
                  if (v != null) notifier.setDefaultPermission(resource, v);
                },
              ),
            ),
          if (permissions.sitePermissions.isNotEmpty) ...[
            const _Header('Site Exceptions'),
            for (final siteEntry in permissions.sitePermissions.entries)
              for (final permEntry in siteEntry.value.entries)
                ListTile(
                  leading: Icon(_iconFor(permEntry.key), color: scheme.secondary),
                  title: Text(
                    siteEntry.key,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(permEntry.key),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButton<PermissionState>(
                        value: permEntry.value,
                        underline: const SizedBox(),
                        items: const [
                          DropdownMenuItem(value: PermissionState.granted, child: Text('Allow')),
                          DropdownMenuItem(value: PermissionState.denied, child: Text('Block')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            notifier.setSitePermission(siteEntry.key, permEntry.key, v);
                          }
                        },
                      ),
                      IconButton(
                        tooltip: 'Remove exception',
                        icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
                        onPressed: () =>
                            notifier.removeSitePermission(siteEntry.key, permEntry.key),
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
      case WebPermissionResources.protectedMedia:
        return Icons.verified_user_outlined;
      default:
        return Icons.security_rounded;
    }
  }
}

class _Header extends StatelessWidget {
  final String title;
  const _Header(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
      ),
    );
  }
}
