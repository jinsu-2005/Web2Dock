import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../platform/system_channel.dart';
import 'permissions_provider.dart';

class WebsitePermissionsScreen extends ConsumerStatefulWidget {
  const WebsitePermissionsScreen({super.key});

  @override
  ConsumerState<WebsitePermissionsScreen> createState() =>
      _WebsitePermissionsScreenState();
}

class _WebsitePermissionsScreenState
    extends ConsumerState<WebsitePermissionsScreen>
    with WidgetsBindingObserver {
  Map<String, String> _osStatuses = const {};
  bool _loadingOs = true;

  static const _osResources = [
    WebPermissionResources.camera,
    WebPermissionResources.microphone,
    WebPermissionResources.location,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshOsStatuses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Refresh live Android OS permission states immediately when returning from App Settings
    if (state == AppLifecycleState.resumed) {
      _refreshOsStatuses();
    }
  }

  Future<void> _refreshOsStatuses() async {
    final map = await SystemChannel.getOsPermissionStatuses();
    if (mounted) {
      setState(() {
        _osStatuses = map;
        _loadingOs = false;
      });
    }
  }

  Future<void> _handleOsPermissionTap(String resource) async {
    final current = _osStatuses[resource] ?? 'not_asked';
    if (current == 'granted') {
      await SystemChannel.openAppSettings();
      return;
    }
    if (current == 'permanently_denied') {
      await _showBlockedInSettingsDialog(resource);
      return;
    }

    final result = await SystemChannel.requestOsPermission(resource);
    await _refreshOsStatuses();
    if (!mounted) return;

    if (result == 'permanently_denied') {
      await _showBlockedInSettingsDialog(resource);
    } else if (result == 'denied') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$resource permission was denied.')),
      );
    }
  }

  Future<void> _showBlockedInSettingsDialog(String resource) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$resource Blocked'),
        content: Text(
          '$resource was permanently denied in Android Settings. '
          'Open App Settings → Permissions to enable it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    if (open == true) {
      await SystemChannel.openAppSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final permissions = ref.watch(permissionsProvider);
    final notifier = ref.read(permissionsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Site Permissions',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: const [
          IconButton(
            tooltip: 'Android App Settings',
            icon: Icon(Icons.settings_applications_outlined),
            onPressed: SystemChannel.openAppSettings,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          // ── Device Permissions (Android OS Level) ─────────────────────────
          const _Header('Device Permissions'),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < _osResources.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 60),
                  _buildOsTile(_osResources[i], scheme),
                ],
              ],
            ),
          ),

          // ── Website Default Rules ─────────────────────────────────────────
          const _Header('Website Defaults'),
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

          // ── Per-Site Overrides ────────────────────────────────────────────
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

  Widget _buildOsTile(String resource, ColorScheme scheme) {
    final status = _osStatuses[resource] ?? 'not_asked';
    final (label, color, actionText) = switch (status) {
      'granted' => ('Allowed', const Color(0xFF22C55E), 'Manage'),
      'permanently_denied' => ('Blocked in Settings', scheme.error, 'Fix'),
      'denied' => ('Denied', const Color(0xFFF59E0B), 'Allow'),
      _ => ('Ask when needed', scheme.onSurfaceVariant, 'Grant'),
    };

    return ListTile(
      leading: Icon(_iconFor(resource), color: color),
      title: Text(
        resource,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        _loadingOs ? 'Checking…' : label,
        style: TextStyle(fontSize: 11.5, color: color),
      ),
      trailing: TextButton(
        onPressed: _loadingOs ? null : () => _handleOsPermissionTap(resource),
        child: Text(actionText, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      onTap: _loadingOs ? null : () => _handleOsPermissionTap(resource),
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
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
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
