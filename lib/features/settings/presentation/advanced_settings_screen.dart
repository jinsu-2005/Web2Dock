import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/app_links.dart';
import '../../../platform/shield_channel.dart';
import '../../../platform/storage_channel.dart';
import '../../../platform/system_channel.dart';
import '../../backup/data/backup_service.dart';
import '../../shield/data/filter_list_manager.dart';
import '../../updates/data/update_service.dart';
import '../../website_app/presentation/web_app_provider.dart';
import '../../website_library/presentation/default_library_provider.dart';
import '../domain/app_settings.dart';
import 'about_screen.dart';
import 'app_settings_provider.dart';
import 'filter_lists_screen.dart';
import 'permissions_provider.dart';
import 'website_permissions_screen.dart';

class AdvancedSettingsScreen extends ConsumerStatefulWidget {
  const AdvancedSettingsScreen({super.key});

  @override
  ConsumerState<AdvancedSettingsScreen> createState() =>
      _AdvancedSettingsScreenState();
}

class _AdvancedSettingsScreenState
    extends ConsumerState<AdvancedSettingsScreen> {
  bool _isUpdatingLists = false;
  bool _isCheckingUpdate = false;
  UpdateCheckResult? _updateResult;
  PrivateDnsStatus _dnsStatus = const PrivateDnsStatus(
    supported: false,
    active: false,
    server: '',
  );
  ShieldStats _shieldStats = const ShieldStats();

  @override
  void initState() {
    super.initState();
    _loadDiagnostics();
  }

  Future<void> _loadDiagnostics() async {
    final results = await Future.wait([
      SystemChannel.getPrivateDnsStatus(),
      ShieldChannel.getStats(),
    ]);
    if (!mounted) return;
    setState(() {
      _dnsStatus = results[0] as PrivateDnsStatus;
      _shieldStats = results[1] as ShieldStats;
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
      final stats = await FilterListManager.syncWithEngine(
        settings,
        forceDownload: true,
      );
      await ref.read(appSettingsProvider.notifier).markFilterListsUpdated();
      if (!mounted) return;
      setState(() => _shieldStats = stats);
      _snack('Updated ${_formatRuleCount(stats.networkRules)} rules.');
    } catch (_) {
      _snack('Update failed. Check your connection.');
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
      final ts = DateTime.now().toIso8601String().split('T').first;
      final outFile = File('${dir.path}/web2dock_backup_$ts.json');
      await outFile.writeAsString(jsonText);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(outFile.path, mimeType: 'application/json')],
          subject: 'Web2Dock Backup ($ts)',
        ),
      );
    } catch (_) {
      _snack('Export failed.');
    }
  }

  Future<void> _showImportBackupDialog() async {
    final ctrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Backup'),
        content: TextField(
          controller: ctrl,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'Paste backup JSON…',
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
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    final raw = ctrl.text.trim();
    ctrl.dispose();
    if (confirmed != true || raw.isEmpty) return;

    try {
      final payload = BackupService.decodeBackup(raw);
      await ref
          .read(webAppNotifierProvider.notifier)
          .restoreLibrary(
            apps: payload.apps,
            folders: payload.folders,
            categories: payload.categories,
          );
      await ref
          .read(appSettingsProvider.notifier)
          .updateSettings(payload.settings);
      for (final e in payload.permissions.defaultPermissions.entries) {
        await ref
            .read(permissionsProvider.notifier)
            .setDefaultPermission(e.key, e.value);
      }
      for (final site in payload.permissions.sitePermissions.entries) {
        for (final p in site.value.entries) {
          await ref
              .read(permissionsProvider.notifier)
              .setSitePermission(site.key, p.key, p.value);
        }
      }
      await ref.read(catalogNotifierProvider.notifier).loadCatalog();
      _snack('Restored ${payload.apps.length} apps.');
    } catch (e) {
      _snack('Invalid backup: $e');
    }
  }

  Future<void> _showCustomCatalogFeedsDialog() async {
    final ctrl = TextEditingController();
    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Catalog Feed'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'JSON Feed URL',
            hintText: 'https://example.com/catalog.json',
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
            child: const Text('Add'),
          ),
        ],
      ),
    );
    final url = ctrl.text.trim();
    ctrl.dispose();
    if (added == true &&
        (url.startsWith('https://') || url.startsWith('http://'))) {
      await ref.read(appSettingsProvider.notifier).addCustomCatalogUrl(url);
      await ref.read(catalogNotifierProvider.notifier).loadCatalog();
      _snack('Catalog feed added.');
    }
  }

  Future<void> _showUserAgentDialog(AppSettings settings) async {
    var mode = settings.userAgentMode;
    final customCtrl = TextEditingController(text: settings.customUserAgent);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('User-Agent'),
          content: RadioGroup<UserAgentMode>(
            groupValue: mode,
            onChanged: (v) {
              if (v != null) setDialogState(() => mode = v);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const RadioListTile<UserAgentMode>(
                  title: Text('Mobile Chrome'),
                  value: UserAgentMode.defaultAgent,
                ),
                const RadioListTile<UserAgentMode>(
                  title: Text('Desktop Chrome'),
                  value: UserAgentMode.desktop,
                ),
                const RadioListTile<UserAgentMode>(
                  title: Text('Custom'),
                  value: UserAgentMode.custom,
                ),
                if (mode == UserAgentMode.custom)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextField(
                      controller: customCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Custom User-Agent',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final customText = customCtrl.text.trim();
    customCtrl.dispose();
    if (saved == true) {
      await ref.read(appSettingsProvider.notifier).setUserAgentMode(mode);
      if (mode == UserAgentMode.custom) {
        await ref
            .read(appSettingsProvider.notifier)
            .setCustomUserAgent(customText);
      }
    }
  }

  Future<void> _showPrivateDnsGuide() async {
    const adguardHost = 'dns.adguard-dns.com';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Private DNS'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _dnsStatus.active
                  ? 'Active: ${_dnsStatus.server.isNotEmpty ? _dnsStatus.server : 'Automatic'}'
                  : 'Not set.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            const Text(
              'Android Settings → Network & Internet → Private DNS → Private DNS provider hostname:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: SelectableText(
                      adguardHost,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: adguardHost));
                      _snack('Copied $adguardHost');
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              SystemChannel.openNetworkSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    await _loadDiagnostics();
  }

  Future<void> _checkForUpdates() async {
    if (_isCheckingUpdate) return;
    setState(() => _isCheckingUpdate = true);
    try {
      final res = await UpdateService.checkForUpdates();
      await ref.read(appSettingsProvider.notifier).markUpdateChecked();
      if (!mounted) return;
      setState(() => _updateResult = res);
      if (res.error != null) {
        _snack('Update check failed (${res.error}).');
      } else if (res.hasUpdate) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Update Available: v${res.latestVersion}'),
            content: SingleChildScrollView(
              child: Text(
                res.releaseNotes.isNotEmpty
                    ? res.releaseNotes
                    : 'A newer version of Web2Dock is ready on GitHub Releases.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Later'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  SystemChannel.openUrl(res.releaseUrl);
                },
                child: const Text('Download'),
              ),
            ],
          ),
        );
      } else {
        _snack('Web2Dock v${res.currentVersion} is up to date.');
      }
    } finally {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  Future<void> _confirmClear(
    String title,
    String body,
    Future<bool> Function() action,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final success = await action();
      _snack(success ? '$title done.' : 'Failed.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          // ── Appearance ────────────────────────────────────────────────────
          const _Section('Appearance'),
          _SettingsGroup(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto_rounded, size: 17),
                        label: Text('Auto'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode_rounded, size: 17),
                        label: Text('Light'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode_rounded, size: 17),
                        label: Text('Dark'),
                      ),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (s) {
                      if (s.isNotEmpty) notifier.setThemeMode(s.first);
                    },
                  ),
                ),
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.dark_mode_outlined,
                badgeColor: const Color(0xFF818CF8),
                title: 'Dark Websites',
                value: settings.forceDarkModeForWebsites,
                onChanged: notifier.setForceDarkMode,
              ),
              const _GroupDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Row(
                  children: [
                    const _IconBadge(
                      icon: Icons.devices_rounded,
                      color: Color(0xFF38BDF8),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Text(
                        'Site Layout',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    SegmentedButton<AppDefaultMode>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: AppDefaultMode.mobile,
                          label: Text('Mobile'),
                        ),
                        ButtonSegment(
                          value: AppDefaultMode.desktop,
                          label: Text('Desktop'),
                        ),
                      ],
                      selected: {settings.defaultMode},
                      onSelectionChanged: (s) {
                        if (s.isNotEmpty) notifier.setDefaultMode(s.first);
                      },
                    ),
                  ],
                ),
              ),
              const _GroupDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const _IconBadge(
                          icon: Icons.text_fields_rounded,
                          color: Color(0xFFA78BFA),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Text(
                            'Text Size',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${settings.defaultTextZoom}%',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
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
            ],
          ),

          // ── Shield ────────────────────────────────────────────────────────
          const _Section('Shield'),
          _SettingsGroup(
            children: [
              _ToggleRow(
                icon: Icons.shield_rounded,
                badgeColor: const Color(0xFF22C55E),
                title: 'Ad Blocker',
                caption: _shieldStats.networkRules > 0
                    ? '${_formatRuleCount(_shieldStats.networkRules)} rules active'
                    : null,
                value: settings.adBlockerEnabled,
                onChanged: (v) async {
                  await notifier.setAdBlockerEnabled(v);
                  await _loadDiagnostics();
                },
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.track_changes_rounded,
                badgeColor: const Color(0xFF14B8A6),
                title: 'Block Trackers',
                value: settings.trackerBlockingEnabled,
                onChanged: settings.adBlockerEnabled
                    ? (v) async {
                        await notifier.setTrackerBlockingEnabled(v);
                        await _loadDiagnostics();
                      }
                    : null,
              ),
              const _GroupDivider(),
              _ActionRow(
                icon: Icons.list_alt_rounded,
                badgeColor: const Color(0xFF6366F1),
                title: 'Filter Lists',
                caption: 'Manage ad & custom block lists',
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const FilterListsScreen(),
                    ),
                  );
                  await _loadDiagnostics();
                },
              ),
              const _GroupDivider(),
              _ActionRow(
                icon: Icons.sync_rounded,
                badgeColor: const Color(0xFF38BDF8),
                title: 'Update Filters',
                caption: settings.filterListsLastUpdated != null
                    ? 'Updated ${_formatRelative(settings.filterListsLastUpdated!)}'
                    : null,
                trailing: _isUpdatingLists
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: _updateFilterLists,
              ),
            ],
          ),

          // ── Privacy & Security ────────────────────────────────────────────
          const _Section('Privacy'),
          _SettingsGroup(
            children: [
              _ToggleRow(
                icon: Icons.https_rounded,
                badgeColor: const Color(0xFF10B981),
                title: 'HTTPS-Only',
                caption: 'Upgrades HTTP links',
                value: settings.httpsOnlyEnabled,
                onChanged: notifier.setHttpsOnlyEnabled,
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.open_in_new_off_rounded,
                badgeColor: const Color(0xFFF59E0B),
                title: 'Block Pop-ups',
                value: settings.popupBlockingEnabled,
                onChanged: notifier.setPopupBlockingEnabled,
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.code_rounded,
                badgeColor: const Color(0xFFEAB308),
                title: 'JavaScript',
                value: settings.javascriptEnabled,
                onChanged: notifier.setJavascriptEnabled,
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.cookie_outlined,
                badgeColor: const Color(0xFFFB923C),
                title: 'Cookies',
                value: settings.cookiesEnabled,
                onChanged: notifier.setCookiesEnabled,
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.hub_outlined,
                badgeColor: const Color(0xFFF97316),
                title: 'Third-Party Cookies',
                value: settings.thirdPartyCookiesEnabled,
                onChanged: settings.cookiesEnabled
                    ? notifier.setThirdPartyCookiesEnabled
                    : null,
              ),
              const _GroupDivider(),
              _ActionRow(
                icon: Icons.manage_accounts_rounded,
                badgeColor: const Color(0xFF8B5CF6),
                title: 'Site Permissions',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const WebsitePermissionsScreen(),
                  ),
                ),
              ),
            ],
          ),

          // ── Browsing & Controls ───────────────────────────────────────────
          const _Section('Browsing'),
          _SettingsGroup(
            children: [
              _ToggleRow(
                icon: Icons.headphones_rounded,
                badgeColor: const Color(0xFFA855F7),
                title: 'Background Play',
                caption: 'Keep audio & PiP running',
                value: settings.backgroundPlaybackEnabled,
                onChanged: notifier.setBackgroundPlayback,
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.history_rounded,
                badgeColor: const Color(0xFF6366F1),
                title: 'Reopen Last App',
                caption: 'Open last used app on launch',
                value: settings.restorePreviousSession,
                onChanged: notifier.setRestorePreviousSession,
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.touch_app_outlined,
                badgeColor: const Color(0xFF3B82F6),
                title: 'Two-Finger Reload',
                value: settings.twoFingerReloadEnabled,
                onChanged: notifier.setTwoFingerReloadEnabled,
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.zoom_in_rounded,
                badgeColor: const Color(0xFF0EA5E9),
                title: 'Pinch to Zoom',
                value: settings.pinchToZoomEnabled,
                onChanged: notifier.setPinchToZoomEnabled,
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.image_outlined,
                badgeColor: const Color(0xFF10B981),
                title: 'Load Images',
                value: settings.loadImagesEnabled,
                onChanged: notifier.setLoadImagesEnabled,
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.open_in_browser_rounded,
                badgeColor: const Color(0xFF14B8A6),
                title: 'External Links',
                caption: 'Open other sites in browser',
                value: settings.openLinksExternally,
                onChanged: notifier.setOpenLinksExternally,
              ),
              const _GroupDivider(),
              _ToggleRow(
                icon: Icons.memory_rounded,
                badgeColor: const Color(0xFF06B6D4),
                title: 'GPU Acceleration',
                value: settings.hardwareAccelerationEnabled,
                onChanged: notifier.setHardwareAcceleration,
              ),
              const _GroupDivider(),
              _ActionRow(
                icon: Icons.person_outline_rounded,
                badgeColor: const Color(0xFFEAB308),
                title: 'User-Agent',
                caption: _uaLabel(settings),
                onTap: () => _showUserAgentDialog(settings),
              ),
              const _GroupDivider(),
              _ActionRow(
                icon: Icons.dns_rounded,
                badgeColor: const Color(0xFF38BDF8),
                title: 'Private DNS',
                caption: _dnsStatus.active
                    ? (_dnsStatus.server.isNotEmpty
                          ? _dnsStatus.server
                          : 'Active')
                    : 'AdGuard DNS guide',
                onTap: _showPrivateDnsGuide,
              ),
            ],
          ),

          // ── Top Handle ────────────────────────────────────────────────────
          const _Section('Top Handle'),
          _SettingsGroup(
            children: [
              _ToggleRow(
                icon: Icons.visibility_off_outlined,
                badgeColor: const Color(0xFF64748B),
                title: 'Hide Top Handle',
                value: settings.hideNotch,
                onChanged: (v) =>
                    notifier.updateSettings(settings.copyWith(hideNotch: v)),
              ),
              if (!settings.hideNotch) ...[
                const _GroupDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      const _IconBadge(
                        icon: Icons.tune_rounded,
                        color: Color(0xFF818CF8),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Text(
                          'Handle Style',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      DropdownButton<String>(
                        value: settings.notchAppearance,
                        underline: const SizedBox(),
                        items: const [
                          DropdownMenuItem(value: 'pill', child: Text('Pill')),
                          DropdownMenuItem(value: 'bar', child: Text('Bar')),
                          DropdownMenuItem(value: 'dot', child: Text('Dot')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            notifier.updateSettings(
                              settings.copyWith(notchAppearance: v),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const _GroupDivider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const _IconBadge(
                            icon: Icons.opacity_rounded,
                            color: Color(0xFF94A3B8),
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Text(
                              'Handle Opacity',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${(settings.notchTransparency * 100).round()}%',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: settings.notchTransparency,
                        min: 0.15,
                        max: 1.0,
                        onChanged: (v) => notifier.updateSettings(
                          settings.copyWith(notchTransparency: v),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),

          // ── Feeds & Backup ────────────────────────────────────────────────
          const _Section('Data & Backup'),
          _SettingsGroup(
            children: [
              _ActionRow(
                icon: Icons.rss_feed_rounded,
                badgeColor: const Color(0xFFF59E0B),
                title: 'Catalog Feeds',
                caption: settings.customCatalogUrls.isEmpty
                    ? 'Add custom catalog JSON URLs'
                    : '${settings.customCatalogUrls.length} feed(s) subscribed',
                trailing: const Icon(Icons.add_rounded, size: 20),
                onTap: _showCustomCatalogFeedsDialog,
              ),
              for (final feedUrl in settings.customCatalogUrls) ...[
                const _GroupDivider(),
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  leading: const Icon(Icons.link_rounded, size: 18),
                  title: Text(
                    feedUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                  trailing: IconButton(
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: scheme.error,
                      size: 18,
                    ),
                    onPressed: () async {
                      await notifier.removeCustomCatalogUrl(feedUrl);
                      await ref
                          .read(catalogNotifierProvider.notifier)
                          .loadCatalog();
                    },
                  ),
                ),
              ],
              const _GroupDivider(),
              _ActionRow(
                icon: Icons.upload_file_rounded,
                badgeColor: const Color(0xFF6366F1),
                title: 'Export Backup',
                caption: 'Save apps & settings to JSON',
                onTap: _exportBackup,
              ),
              const _GroupDivider(),
              _ActionRow(
                icon: Icons.download_rounded,
                badgeColor: const Color(0xFF38BDF8),
                title: 'Restore Backup',
                caption: 'Import apps & settings from JSON',
                onTap: _showImportBackupDialog,
              ),
            ],
          ),

          // ── Storage ───────────────────────────────────────────────────────
          const _Section('Storage'),
          _SettingsGroup(
            children: [
              _ActionRow(
                icon: Icons.delete_sweep_outlined,
                badgeColor: const Color(0xFFEF4444),
                title: 'Clear Cache',
                onTap: () => _confirmClear(
                  'Clear Cache',
                  'Delete cached files across all apps?',
                  StorageChannel.clearCache,
                ),
              ),
              const _GroupDivider(),
              _ActionRow(
                icon: Icons.cookie_outlined,
                badgeColor: const Color(0xFFF97316),
                title: 'Clear Cookies',
                caption: 'Logs out of all apps',
                onTap: () => _confirmClear(
                  'Clear Cookies',
                  'Remove cookies and sign out of all apps?',
                  StorageChannel.clearCookies,
                ),
              ),
              const _GroupDivider(),
              _ActionRow(
                icon: Icons.cleaning_services_outlined,
                badgeColor: const Color(0xFFDC2626),
                title: 'Clear All Data',
                caption: 'Wipes cache, cookies & storage',
                onTap: () => _confirmClear(
                  'Clear All Data',
                  'Wipe cache, cookies, and storage for every app?',
                  StorageChannel.clearAllData,
                ),
              ),
            ],
          ),

          // ── Updates ───────────────────────────────────────────────────────
          const _Section('Updates'),
          _SettingsGroup(
            children: [
              _ToggleRow(
                icon: Icons.system_update_rounded,
                badgeColor: const Color(0xFF22C55E),
                title: 'Auto-Detect Updates',
                caption: 'Check GitHub Releases automatically',
                value: settings.autoCheckUpdates,
                onChanged: notifier.setAutoCheckUpdates,
              ),
              const _GroupDivider(),
              _ActionRow(
                icon: Icons.refresh_rounded,
                badgeColor: const Color(0xFF38BDF8),
                title: 'Check for Updates',
                caption: _updateResult != null
                    ? (_updateResult!.hasUpdate
                          ? 'Update available: v${_updateResult!.latestVersion}'
                          : 'Up to date (v${AppLinks.appVersion})')
                    : 'Current: v${AppLinks.appVersion}',
                trailing: _isCheckingUpdate
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: _checkForUpdates,
              ),
            ],
          ),

          // ── About ─────────────────────────────────────────────────────────
          const _Section('About'),
          _SettingsGroup(
            children: [
              _ActionRow(
                icon: Icons.info_outline_rounded,
                badgeColor: const Color(0xFF6366F1),
                title: '${AppLinks.appName} v${AppLinks.appVersion}',
                caption: 'GitHub, Releases, Issues & Sponsor',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AboutScreen()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatRuleCount(int count) {
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}k';
    }
    return '$count';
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
        return 'Mobile Chrome';
      case UserAgentMode.desktop:
        return 'Desktop Chrome';
      case UserAgentMode.custom:
        return s.customUserAgent.isEmpty ? 'Custom' : s.customUserAgent;
    }
  }
}

class _Section extends StatelessWidget {
  final String title;
  const _Section(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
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

class _SettingsGroup extends StatelessWidget {
  final List<Widget> children;
  const _SettingsGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _GroupDivider extends StatelessWidget {
  const _GroupDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 64,
      color: Theme.of(
        context,
      ).colorScheme.outlineVariant.withValues(alpha: 0.45),
    );
  }
}

class _IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _IconBadge({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color, size: 19),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final IconData icon;
  final Color badgeColor;
  final String title;
  final String? caption;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _ToggleRow({
    required this.icon,
    required this.badgeColor,
    required this.title,
    this.caption,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      secondary: _IconBadge(icon: icon, color: badgeColor),
      title: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      subtitle: caption != null
          ? Text(
              caption!,
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            )
          : null,
      value: value,
      onChanged: onChanged,
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final Color badgeColor;
  final String title;
  final String? caption;
  final Widget? trailing;
  final VoidCallback onTap;

  const _ActionRow({
    required this.icon,
    required this.badgeColor,
    required this.title,
    this.caption,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: _IconBadge(icon: icon, color: badgeColor),
      title: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      subtitle: caption != null
          ? Text(
              caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            )
          : null,
      trailing:
          trailing ??
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
      onTap: onTap,
    );
  }
}
