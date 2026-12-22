import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../platform/system_channel.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/app_settings_provider.dart';
import '../domain/web_app.dart';

class AppSettingsSheet extends ConsumerStatefulWidget {
  final WebApp app;
  final ValueChanged<WebApp> onUpdateApp;
  final VoidCallback onPinShortcut;
  final VoidCallback onClearData;
  final VoidCallback onUninstall;
  final VoidCallback onCustomize;

  const AppSettingsSheet({
    super.key,
    required this.app,
    required this.onUpdateApp,
    required this.onPinShortcut,
    required this.onClearData,
    required this.onUninstall,
    required this.onCustomize,
  });

  @override
  ConsumerState<AppSettingsSheet> createState() => _AppSettingsSheetState();
}

class _AppSettingsSheetState extends ConsumerState<AppSettingsSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _customUaController;
  late final TextEditingController _refreshIntervalController;
  late WebApp _app;
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    _app = widget.app;
    _nameController = TextEditingController(text: _app.effectiveDisplayName);
    _customUaController = TextEditingController(text: _app.customUserAgent);
    _refreshIntervalController = TextEditingController(
      text: _app.autoRefreshIntervalOverride?.toString() ?? '',
    );
    SystemChannel.isBiometricAvailable().then((ok) {
      if (mounted) setState(() => _biometricAvailable = ok);
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _customUaController.dispose();
    _refreshIntervalController.dispose();
    super.dispose();
  }

  void _update(WebApp updated) {
    setState(() => _app = updated);
    widget.onUpdateApp(updated);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final scheme = Theme.of(context).colorScheme;
    final isJsActive = _app.jsEnabledOverride ?? settings.javascriptEnabled;
    final currentZoom = _app.textZoomOverride ?? settings.defaultTextZoom;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'App Settings',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),

            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'App Name',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) {
                final trimmed = v.trim();
                _update(
                  _app.copyWith(
                    customDisplayName: trimmed == _app.name ? '' : trimmed,
                  ),
                );
              },
            ),
            const SizedBox(height: 12),

            if (_biometricAvailable)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(Icons.fingerprint_rounded, color: scheme.primary),
                title: const Text(
                  'Biometric Lock',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                value: _app.isBiometricLocked,
                onChanged: (v) => _update(_app.copyWith(isBiometricLocked: v)),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                Icons.visibility_off_outlined,
                color: scheme.secondary,
              ),
              title: const Text(
                'Incognito Mode',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Clears data on close',
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
              ),
              value: _app.isIncognito,
              onChanged: (v) => _update(_app.copyWith(isIncognito: v)),
            ),
            const SizedBox(height: 10),

            Text(
              'OVERRIDES',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  _OverrideSegmented(
                    label: 'Ad Blocker',
                    currentValue: _app.shieldEnabledOverride,
                    globalValue: settings.adBlockerEnabled,
                    onChanged: (v) =>
                        _update(_app.copyWith(shieldEnabledOverride: v)),
                  ),
                  const Divider(height: 1),
                  _OverrideSegmented(
                    label: 'Desktop Mode',
                    currentValue: _app.desktopModeOverride,
                    globalValue: settings.defaultMode == AppDefaultMode.desktop,
                    onChanged: (v) =>
                        _update(_app.copyWith(desktopModeOverride: v)),
                  ),
                  const Divider(height: 1),
                  _OverrideSegmented(
                    label: 'HTTPS-Only',
                    currentValue: _app.httpsOnlyOverride,
                    globalValue: settings.httpsOnlyEnabled,
                    onChanged: (v) =>
                        _update(_app.copyWith(httpsOnlyOverride: v)),
                  ),
                  const Divider(height: 1),
                  _OverrideSegmented(
                    label: 'JavaScript',
                    currentValue: _app.jsEnabledOverride,
                    globalValue: settings.javascriptEnabled,
                    onChanged: (v) =>
                        _update(_app.copyWith(jsEnabledOverride: v)),
                  ),
                  if (!isJsActive)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Text(
                        'May break logins and video players.',
                        style: TextStyle(color: scheme.error, fontSize: 11.5),
                      ),
                    ),
                  const Divider(height: 1),
                  _OverrideSegmented(
                    label: 'Cookies',
                    currentValue: _app.cookiesEnabledOverride,
                    globalValue: settings.cookiesEnabled,
                    onChanged: (v) =>
                        _update(_app.copyWith(cookiesEnabledOverride: v)),
                  ),
                  const Divider(height: 1),
                  _OverrideSegmented(
                    label: 'Third-Party Cookies',
                    currentValue: _app.thirdPartyCookiesEnabledOverride,
                    globalValue: settings.thirdPartyCookiesEnabled,
                    onChanged: (v) => _update(
                      _app.copyWith(thirdPartyCookiesEnabledOverride: v),
                    ),
                  ),
                  const Divider(height: 1),
                  _OverrideSegmented(
                    label: 'Pinch to Zoom',
                    currentValue: _app.pinchToZoomEnabledOverride,
                    globalValue: settings.pinchToZoomEnabled,
                    onChanged: (v) =>
                        _update(_app.copyWith(pinchToZoomEnabledOverride: v)),
                  ),
                  const Divider(height: 1),
                  _OverrideSegmented(
                    label: 'Load Images',
                    currentValue: _app.loadImagesEnabledOverride,
                    globalValue: settings.loadImagesEnabled,
                    onChanged: (v) =>
                        _update(_app.copyWith(loadImagesEnabledOverride: v)),
                  ),
                  const Divider(height: 1),
                  _OverrideSegmented(
                    label: 'External Links',
                    currentValue: _app.openLinksExternallyOverride,
                    globalValue: settings.openLinksExternally,
                    onChanged: (v) =>
                        _update(_app.copyWith(openLinksExternallyOverride: v)),
                  ),
                  const Divider(height: 1),
                  _OverrideSegmented(
                    label: 'Auto Refresh',
                    currentValue: _app.autoRefreshEnabledOverride,
                    globalValue: settings.autoRefreshEnabled,
                    onChanged: (v) =>
                        _update(_app.copyWith(autoRefreshEnabledOverride: v)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Refresh Seconds',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        SizedBox(
                          width: 84,
                          child: TextField(
                            controller: _refreshIntervalController,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: '${settings.autoRefreshInterval}',
                              border: const OutlineInputBorder(),
                            ),
                            onSubmitted: (v) {
                              final parsed = int.tryParse(v.trim());
                              _update(
                                _app.copyWith(
                                  autoRefreshIntervalOverride: parsed?.clamp(
                                    5,
                                    3600,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Text Size',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              '$currentZoom%',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: currentZoom.toDouble(),
                          min: 70,
                          max: 160,
                          divisions: 9,
                          onChanged: (v) =>
                              _update(_app.copyWith(textZoomOverride: v.round())),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            TextField(
              controller: _customUaController,
              decoration: const InputDecoration(
                labelText: 'Custom User-Agent',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) => _update(_app.copyWith(customUserAgent: v.trim())),
            ),
            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  _customUaController.clear();
                  _refreshIntervalController.clear();
                  _update(
                    _app.copyWith(
                      customUserAgent: '',
                      jsEnabledOverride: null,
                      cookiesEnabledOverride: null,
                      thirdPartyCookiesEnabledOverride: null,
                      desktopModeOverride: null,
                      shieldEnabledOverride: null,
                      autoRefreshEnabledOverride: null,
                      autoRefreshIntervalOverride: null,
                      pinchToZoomEnabledOverride: null,
                      openLinksExternallyOverride: null,
                      loadImagesEnabledOverride: null,
                      httpsOnlyOverride: null,
                      textZoomOverride: null,
                    ),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Reset to defaults.')),
                  );
                },
                icon: const Icon(Icons.restore_rounded),
                label: const Text('Reset Overrides'),
              ),
            ),
            const SizedBox(height: 16),

            Text(
              'ACTIONS',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: scheme.primary,
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.share_rounded),
              title: const Text(
                'Share Link',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () {
                SharePlus.instance.share(
                  ShareParams(
                    uri: Uri.tryParse(_app.url),
                    text: _app.url,
                    subject: _app.effectiveDisplayName,
                  ),
                );
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.edit_outlined),
              title: const Text(
                'Edit App',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: widget.onCustomize,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.add_to_home_screen_rounded),
              title: const Text(
                'Pin Shortcut',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: widget.onPinShortcut,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cleaning_services_outlined),
              title: const Text(
                'Clear App Data',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'This app only',
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
              ),
              onTap: widget.onClearData,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.delete_outline_rounded, color: scheme.error),
              title: Text(
                'Uninstall',
                style: TextStyle(
                  color: scheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: widget.onUninstall,
            ),
          ],
        ),
      ),
    );
  }
}

class _OverrideSegmented extends StatelessWidget {
  final String label;
  final bool? currentValue;
  final bool globalValue;
  final ValueChanged<bool?> onChanged;

  const _OverrideSegmented({
    required this.label,
    required this.currentValue,
    required this.globalValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool?>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment<bool?>(
                  value: null,
                  label: FittedBox(
                    child: Text('Auto (${globalValue ? "On" : "Off"})'),
                  ),
                ),
                const ButtonSegment<bool?>(value: true, label: Text('On')),
                const ButtonSegment<bool?>(value: false, label: Text('Off')),
              ],
              selected: {currentValue},
              onSelectionChanged: (s) {
                if (s.isNotEmpty) onChanged(s.first);
              },
            ),
          ),
        ],
      ),
    );
  }
}
