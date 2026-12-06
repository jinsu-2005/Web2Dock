import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../platform/shield_channel.dart';
import '../../../platform/storage_channel.dart';
import '../../../platform/system_channel.dart';
import '../../backup/data/backup_service.dart';
import '../../shield/data/filter_list_manager.dart';
import '../../website_app/presentation/web_app_provider.dart';
import '../../website_library/presentation/default_library_provider.dart';
import '../domain/app_settings.dart';
import 'app_settings_provider.dart';
import 'filter_lists_screen.dart';
import 'permissions_provider.dart';
import 'website_permissions_screen.dart';

class AdvancedSettingsScreen extends ConsumerStatefulWidget {
  const AdvancedSettingsScreen({super.key});

  @override
  ConsumerState<AdvancedSettingsScreen> createState() => _AdvancedSettingsScreenState();
}

class _AdvancedSettingsScreenState extends ConsumerState<AdvancedSettingsScreen> {
  bool _isUpdatingLists = false;
  PrivateDnsStatus _dnsStatus = const PrivateDnsStatus(supported: false, active: false, server: '');
  ShieldStats _shieldStats = const ShieldStats();
  bool _multiProfileSupported = false;

  @override
  void initState() {
    super.initState();
    _loadDiagnostics();
  }

  Future<void> _loadDiagnostics() async {
    final results = await Future.wait([
      SystemChannel.getPrivateDnsStatus(),
      ShieldChannel.getStats(),
      SystemChannel.isMultiProfileSupported(),
    ]);
    if (!mounted) return;
    setState(() {
      _dnsStatus = results[0] as PrivateDnsStatus;
      _shieldStats = results[1] as ShieldStats;
      _multiProfileSupported = results[2] as bool;
    });
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _updateFilterLists() async {
    if (_isUpdatingLists) return;
    setState(() => _isUpdatingLists = true);
    try {
      final settings = ref.read(appSettingsProvider);
      final stats = await FilterListManager.syncWithEngine(settings, forceDownload: true);
      await ref.read(appSettingsProvider.notifier).markFilterListsUpdated();
      if (!mounted) return;
      setState(() => _shieldStats = stats);
      _snack('Updated ${stats.loadedFiles} lists (${stats.networkRules} network rules).');
    } catch (_) {
      _snack('Could not update filter lists. Check your connection.');
    } finally {
      if (mounted) setState(() => _isUpdatingLists = false);
    }
  }

  Future<void> _exportBackup() async {
    try {
      final lib = ref.read(webAppNotifierProvider);
      final settings = ref.read(appSettingsProvider);
      final perms = ref.read(permissionsProvider);
      final jsonText = BackupService.encodeBackup(
        BackupPayload(
          apps: lib.apps,
          folders: lib.folders,
          categories: lib.categories,
          settings: settings,
          permissions: perms,
        ),
      );
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/web2dock_backup.json');
      await file.writeAsString(jsonText);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'Web2Dock Backup',
        ),
      );
    } catch (e) {
      _snack('Backup export failed: $e');
    }
  }

  Future<void> _showImportBackupDialog() async {
    final ctrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Backup (JSON)'),
        content: TextField(
          controller: ctrl,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Paste exported Web2Dock JSON backup here…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore')),
        ],
      ),
    );
    final raw = ctrl.text.trim();
    ctrl.dispose();

    if (confirmed != true || raw.isEmpty) return;
    try {
      final payload = BackupService.decodeBackup(raw);
      await ref.read(webAppNotifierProvider.notifier).restoreLibrary(
            apps: payload.apps,
            folders: payload.folders,
            categories: payload.categories,
          );
      await ref.read(appSettingsProvider.notifier).updateSettings(payload.settings);
      await FilterListManager.syncWithEngine(payload.settings);
      _snack('Restored ${payload.apps.length} apps and settings.');
    } catch (e) {
      _snack('Invalid backup JSON: $e');
    }
  }

  Future<void> _showCustomCatalogFeedsDialog() async {
    final ctrl = TextEditingController();
    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Custom Catalog Feed'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Enter a URL pointing to a Web2Dock JSON catalog file containing categories and apps.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Catalog JSON URL',
                hintText: 'https://example.com/catalog.json',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add Feed')),
        ],
      ),
    );
    final url = ctrl.text.trim();
    ctrl.dispose();

    if (added == true && (url.startsWith('https://') || url.startsWith('http://'))) {
      await ref.read(appSettingsProvider.notifier).addCustomCatalogUrl(url);
      await ref.read(catalogNotifierProvider.notifier).loadCatalog();
      _snack('Custom catalog feed added and synced.');
    }
  }

  Future<void> _showUserAgentDialog(AppSettings settings) async {
    final ctrl = TextEditingController(text: settings.customUserAgent);
    var selected = settings.userAgentMode;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('User-Agent'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioGroup<UserAgentMode>(
                groupValue: selected,
                onChanged: (v) {
                  if (v != null) setDialogState(() => selected = v);
                },
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RadioListTile<UserAgentMode>(
                      title: Text('Clean Mobile Chrome (Recommended)'),
                      subtitle: Text('Matches device Chromium without WebView markers'),
                      value: UserAgentMode.defaultAgent,
                    ),
                    RadioListTile<UserAgentMode>(
                      title: Text('Desktop Chrome'),
                      subtitle: Text('Requests desktop sites with matching Chromium version'),
                      value: UserAgentMode.desktop,
                    ),
                    RadioListTile<UserAgentMode>(
                      title: Text('Custom'),
                      value: UserAgentMode.custom,
                    ),
                  ],
                ),
              ),
              if (selected == UserAgentMode.custom)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextField(
                    controller: ctrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Paste custom User-Agent string…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );

    final customVal = ctrl.text.trim();
    ctrl.dispose();

    if (saved == true) {
      await ref.read(appSettingsProvider.notifier).setUserAgentMode(selected);
      if (selected == UserAgentMode.custom) {
        await ref.read(appSettingsProvider.notifier).setCustomUserAgent(customVal);
      }
    }
  }

  void _showPrivateDnsGuide() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Android Private DNS'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _dnsStatus.active
                  ? 'System Private DNS is ACTIVE${_dnsStatus.server.isNotEmpty ? ' (${_dnsStatus.server})' : ''}.'
                  : 'System Private DNS is currently off or automatic.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            const Text(
              'Android WebView always uses the system DNS resolver. For extra system-wide DNS ad-blocking, set Private DNS hostname in Android Settings:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            _DnsCopyRow(label: 'AdGuard DNS', host: 'dns.adguard-dns.com', onCopied: _snack),
            const SizedBox(height: 8),
            _DnsCopyRow(label: 'AdGuard Family', host: 'family.adguard-dns.com', onCopied: _snack),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              SystemChannel.openNetworkSettings();
            },
            child: const Text('Open Network Settings'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmClear(String title, String msg, Future<bool> Function() action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(msg),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (ok == true) {
      final success = await action();
      _snack(success ? '$title completed.' : 'Operation failed.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          // ── Appearance ────────────────────────────────────────────────────
          const _Section('Appearance'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded), label: Text('System')),
                ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded), label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded), label: Text('Dark')),
              ],
              selected: {settings.themeMode},
              onSelectionChanged: (s) {
                if (s.isNotEmpty) notifier.setThemeMode(s.first);
              },
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.dark_mode_outlined),
            title: const Text('Force Dark Mode for Websites'),
            subtitle: const Text('Algorithmic darkening for light web pages'),
            value: settings.forceDarkModeForWebsites,
            onChanged: notifier.setForceDarkMode,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Default Site Layout'),
                SegmentedButton<AppDefaultMode>(
                  segments: const [
                    ButtonSegment(value: AppDefaultMode.mobile, label: Text('Mobile')),
                    ButtonSegment(value: AppDefaultMode.desktop, label: Text('Desktop')),
                  ],
                  selected: {settings.defaultMode},
                  onSelectionChanged: (s) {
                    if (s.isNotEmpty) notifier.setDefaultMode(s.first);
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Default Text Zoom'),
                    Text('${settings.defaultTextZoom}%', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
                Slider(
                  value: settings.defaultTextZoom.toDouble(),
                  min: 70,
                  max: 160,
                  divisions: 9,
                  onChanged: (v) => notifier.setDefaultTextZoom(v.round()),
                ),
              ],
            ),
          ),

          // ── Web2Dock Shield ───────────────────────────────────────────────
          const _Section('Web2Dock Shield (Ad & Tracker Blocker)'),
          SwitchListTile(
            secondary: Icon(Icons.shield_rounded, color: Colors.greenAccent.shade400),
            title: const Text('Enable Shield Globally'),
            subtitle: Text(
              '${_shieldStats.networkRules} network & ${_shieldStats.cosmeticRules} cosmetic rules active',
            ),
            value: settings.adBlockerEnabled,
            onChanged: (v) async {
              await notifier.setAdBlockerEnabled(v);
              await _loadDiagnostics();
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.track_changes_rounded),
            title: const Text('Tracker & Privacy Lists'),
            subtitle: const Text('Include EasyPrivacy, uBlock Privacy, and Peter Lowe lists'),
            value: settings.trackerBlockingEnabled,
            onChanged: settings.adBlockerEnabled
                ? (v) async {
                    await notifier.setTrackerBlockingEnabled(v);
                    await _loadDiagnostics();
                  }
                : null,
          ),
          ListTile(
            leading: const Icon(Icons.list_alt_rounded),
            title: const Text('Manage Filter Lists'),
            subtitle: const Text('Toggle built-in lists or add custom filter URLs'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const FilterListsScreen()),
              );
              await _loadDiagnostics();
            },
          ),
          ListTile(
            leading: const Icon(Icons.update_rounded),
            title: const Text('Update Filter Lists Now'),
            subtitle: Text(
              settings.filterListsLastUpdated != null
                  ? 'Last updated: ${_formatRelative(settings.filterListsLastUpdated!)}'
                  : 'Never updated',
            ),
            trailing: _isUpdatingLists
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.chevron_right_rounded),
            onTap: _updateFilterLists,
          ),

          // ── Privacy & Security ────────────────────────────────────────────
          const _Section('Privacy & Security'),
          SwitchListTile(
            secondary: const Icon(Icons.https_rounded),
            title: const Text('HTTPS-Only Mode'),
            subtitle: const Text('Automatically upgrade public HTTP links to HTTPS'),
            value: settings.httpsOnlyEnabled,
            onChanged: notifier.setHttpsOnlyEnabled,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.open_in_new_off_rounded),
            title: const Text('Block Pop-ups'),
            subtitle: const Text('Block unrequested pop-unders & automatic new windows'),
            value: settings.popupBlockingEnabled,
            onChanged: notifier.setPopupBlockingEnabled,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.code_rounded),
            title: const Text('JavaScript'),
            subtitle: const Text('Required by most modern web apps'),
            value: settings.javascriptEnabled,
            onChanged: notifier.setJavascriptEnabled,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.cookie_outlined),
            title: const Text('Cookies'),
            subtitle: Text(
              _multiProfileSupported
                  ? 'Isolated per app via WebKit Multi-Profile'
                  : 'Allow websites to store cookies',
            ),
            value: settings.cookiesEnabled,
            onChanged: notifier.setCookiesEnabled,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.hub_outlined),
            title: const Text('Third-Party Cookies'),
            subtitle: const Text('Needed for some embedded logins and media'),
            value: settings.thirdPartyCookiesEnabled,
            onChanged: settings.cookiesEnabled ? notifier.setThirdPartyCookiesEnabled : null,
          ),
          ListTile(
            leading: const Icon(Icons.manage_accounts_rounded),
            title: const Text('Website Permissions'),
            subtitle: const Text('Camera, microphone, location & protected media'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WebsitePermissionsScreen()),
            ),
          ),

          // ── Browsing, Gestures & Performance ──────────────────────────────
          const _Section('Browsing & Performance'),
          SwitchListTile(
            secondary: const Icon(Icons.headphones_rounded),
            title: const Text('Background Playback'),
            subtitle: const Text('Keep audio & PiP playing when switching apps'),
            value: settings.backgroundPlaybackEnabled,
            onChanged: notifier.setBackgroundPlayback,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.history_rounded),
            title: const Text('Restore Previous Session'),
            subtitle: const Text('Reopen your last used WebApp on launch'),
            value: settings.restorePreviousSession,
            onChanged: notifier.setRestorePreviousSession,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.touch_app_outlined),
            title: const Text('Two-Finger Swipe to Reload'),
            value: settings.twoFingerReloadEnabled,
            onChanged: notifier.setTwoFingerReloadEnabled,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.zoom_in_rounded),
            title: const Text('Pinch-to-Zoom'),
            value: settings.pinchToZoomEnabled,
            onChanged: notifier.setPinchToZoomEnabled,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.image_outlined),
            title: const Text('Load Images'),
            value: settings.loadImagesEnabled,
            onChanged: notifier.setLoadImagesEnabled,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.open_in_browser_rounded),
            title: const Text('Open External Links in Browser'),
            subtitle: const Text('Open cross-domain links in Chrome Custom Tabs'),
            value: settings.openLinksExternally,
            onChanged: notifier.setOpenLinksExternally,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.memory_rounded),
            title: const Text('Hardware Acceleration'),
            subtitle: const Text('GPU compositing for smooth scrolling and video'),
            value: settings.hardwareAccelerationEnabled,
            onChanged: notifier.setHardwareAcceleration,
          ),
          ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: const Text('User-Agent'),
            subtitle: Text(_uaLabel(settings)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showUserAgentDialog(settings),
          ),
          ListTile(
            leading: const Icon(Icons.dns_rounded),
            title: const Text('System Private DNS Status'),
            subtitle: Text(
              _dnsStatus.active
                  ? 'Active${_dnsStatus.server.isNotEmpty ? ': ${_dnsStatus.server}' : ''}'
                  : 'Tap for AdGuard DNS setup guide',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _showPrivateDnsGuide,
          ),

          // ── Toolbar Notch ─────────────────────────────────────────────────
          const _Section('Session Toolbar Trigger'),
          SwitchListTile(
            secondary: const Icon(Icons.visibility_off_outlined),
            title: const Text('Hide Top Notch Trigger'),
            value: settings.hideNotch,
            onChanged: (v) => notifier.updateSettings(settings.copyWith(hideNotch: v)),
          ),
          if (!settings.hideNotch) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Notch Style'),
                  DropdownButton<String>(
                    value: settings.notchAppearance,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 'pill', child: Text('Pill')),
                      DropdownMenuItem(value: 'bar', child: Text('Flat Bar')),
                      DropdownMenuItem(value: 'dot', child: Text('Dot')),
                    ],
                    onChanged: (v) {
                      if (v != null) notifier.updateSettings(settings.copyWith(notchAppearance: v));
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Slider(
                value: settings.notchTransparency,
                min: 0.15,
                max: 1.0,
                onChanged: (v) => notifier.updateSettings(settings.copyWith(notchTransparency: v)),
              ),
            ),
          ],

          // ── Catalog Feeds & Backup ────────────────────────────────────────
          const _Section('Catalog Feeds & Backup'),
          ListTile(
            leading: const Icon(Icons.rss_feed_rounded),
            title: const Text('Add Custom Catalog JSON Feed'),
            subtitle: Text('${settings.customCatalogUrls.length} custom feed(s) subscribed'),
            trailing: const Icon(Icons.add_rounded),
            onTap: _showCustomCatalogFeedsDialog,
          ),
          for (final feedUrl in settings.customCatalogUrls)
            ListTile(
              dense: true,
              leading: const Icon(Icons.link_rounded),
              title: Text(feedUrl, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
                onPressed: () async {
                  await notifier.removeCustomCatalogUrl(feedUrl);
                  await ref.read(catalogNotifierProvider.notifier).loadCatalog();
                },
              ),
            ),
          ListTile(
            leading: const Icon(Icons.upload_file_rounded),
            title: const Text('Export Backup (JSON)'),
            subtitle: const Text('Export all installed WebApps, folders, categories & settings'),
            onTap: _exportBackup,
          ),
          ListTile(
            leading: const Icon(Icons.download_rounded),
            title: const Text('Restore Backup (JSON)'),
            subtitle: const Text('Restore WebApps and settings from exported JSON'),
            onTap: _showImportBackupDialog,
          ),

          // ── Storage ───────────────────────────────────────────────────────
          const _Section('Storage & Data'),
          ListTile(
            leading: Icon(Icons.delete_sweep_outlined, color: scheme.error),
            title: const Text('Clear Web Cache'),
            onTap: () => _confirmClear(
              'Clear Cache',
              'Delete cached web files across all apps?',
              StorageChannel.clearCache,
            ),
          ),
          ListTile(
            leading: Icon(Icons.cookie_outlined, color: scheme.error),
            title: const Text('Clear All Cookies'),
            subtitle: const Text('Signs you out of all isolated WebApp sessions'),
            onTap: () => _confirmClear(
              'Clear Cookies',
              'Remove cookies across all WebApps?',
              StorageChannel.clearCookies,
            ),
          ),
          ListTile(
            leading: Icon(Icons.cleaning_services_outlined, color: scheme.error),
            title: const Text('Clear All Browsing Data'),
            subtitle: const Text('Clears cache, cookies, and web storage across all profiles'),
            onTap: () => _confirmClear(
              'Clear All Browsing Data',
              'This wipes cache, cookies, and site storage for every WebApp.',
              StorageChannel.clearAllData,
            ),
          ),

          // ── About / Open Source ───────────────────────────────────────────
          const _Section('About Web2Dock'),
          ListTile(
            leading: const Icon(Icons.code_rounded),
            title: const Text('Web2Dock v2.0.0'),
            subtitle: const Text('Open Source under GNU GPL-3.0 • By Jinsu J'),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => SystemChannel.openUrl('https://github.com/jinsu-2005/WebFuseX'),
          ),
        ],
      ),
    );
  }

  String _formatRelative(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  String _uaLabel(AppSettings s) {
    switch (s.userAgentMode) {
      case UserAgentMode.defaultAgent:
        return 'Clean Mobile Chrome';
      case UserAgentMode.desktop:
        return 'Desktop Chrome';
      case UserAgentMode.custom:
        return s.customUserAgent.isNotEmpty ? s.customUserAgent : 'Custom (not set)';
    }
  }
}

class _Section extends StatelessWidget {
  final String title;
  const _Section(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 6),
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

class _DnsCopyRow extends StatelessWidget {
  final String label;
  final String host;
  final ValueChanged<String> onCopied;

  const _DnsCopyRow({
    required this.label,
    required this.host,
    required this.onCopied,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              Text(host, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Copy hostname',
          icon: const Icon(Icons.copy_rounded, size: 18),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: host));
            onCopied('Copied $host');
          },
        ),
      ],
    );
  }
}
