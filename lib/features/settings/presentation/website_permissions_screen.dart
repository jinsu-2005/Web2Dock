import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../platform/system_channel.dart';
import 'permissions_provider.dart';

/// Privacy-first permissions screen.
///
/// Camera, Microphone, and Location are OFF by default and Web2Dock never
/// prompts for Android OS permissions up front. Switching a permission to
/// "Ask when requested" only triggers a prompt if a website actually asks.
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
    if (state == AppLifecycleState.resumed) {
      _refreshOsStatuses();
    }
  }

  Future<void> _refreshOsStatuses() async {
    final map = await SystemChannel.getOsPermissionStatuses();
    if (mounted) {
      setState(() => _osStatuses = map);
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
          'Permissions',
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
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
        children: [
          // Compact privacy note (never nags user to pre-grant permissions)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Camera, Mic, and Location stay off by default. Android only asks if you turn one on and a site requests it.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Site Access Controls ──────────────────────────────────────────
          const _Header('Site Access'),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < WebPermissionResources.all.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 60),
                  _buildResourceRow(
                    resource: WebPermissionResources.all[i],
                    state: permissions
                            .defaultPermissions[WebPermissionResources.all[i]] ??
                        (WebPermissionResources.all[i] ==
                                WebPermissionResources.protectedMedia
                            ? PermissionState.prompt
                            : PermissionState.denied),
                    osStatus: _osStatuses[WebPermissionResources.all[i]],
                    scheme: scheme,
                    onToggle: (enabled) => notifier.setDefaultPermission(
                      WebPermissionResources.all[i],
                      enabled ? PermissionState.prompt : PermissionState.denied,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Saved Per-Site Overrides ──────────────────────────────────────
          if (permissions.sitePermissions.isNotEmpty) ...[
            const _Header('Saved Sites'),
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
                              tooltip: 'Remove',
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

  Widget _buildResourceRow({
    required String resource,
    required PermissionState state,
    required String? osStatus,
    required ColorScheme scheme,
    required ValueChanged<bool> onToggle,
  }) {
    final isAskEnabled = state != PermissionState.denied;
    String subtitle;
    Color subtitleColor = scheme.onSurfaceVariant;

    if (!isAskEnabled) {
      subtitle = osStatus == 'granted'
          ? 'Off · Allowed in Android Settings'
          : 'Off';
    } else if (osStatus == 'permanently_denied') {
      subtitle = 'Blocked in Android Settings';
      subtitleColor = scheme.error;
    } else {
      subtitle = 'Ask when a site requests';
    }

    return InkWell(
      onTap: () => onToggle(!isAskEnabled),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: (isAskEnabled ? scheme.primary : scheme.onSurfaceVariant)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _iconFor(resource),
                size: 18,
                color: isAskEnabled ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    resource,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11.5, color: subtitleColor),
                  ),
                ],
              ),
            ),
            if (isAskEnabled && osStatus == 'permanently_denied')
              const TextButton(
                onPressed: SystemChannel.openAppSettings,
                child: Text(
                  'Settings',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            Switch(value: isAskEnabled, onChanged: onToggle),
          ],
        ),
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
