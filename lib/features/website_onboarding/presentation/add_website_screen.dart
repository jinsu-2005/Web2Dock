import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/color_utils.dart';
import '../../../core/widgets/app_icon_avatar.dart';
import '../../../platform/metadata_fetcher.dart';
import '../../../platform/shortcut_channel.dart';
import '../../../platform/system_channel.dart';
import '../../website_app/domain/web_app.dart';
import '../../website_app/presentation/web_app_provider.dart';

enum _OnboardingStep { enterUrl, fetching, review }

/// Guides the user through turning any URL into an isolated Web2Dock app:
///   1. Enter website address
///   2. Fetch metadata (title, favicon, theme color)
///   3. Customize identity, category, security toggles & install
class AddWebsiteScreen extends ConsumerStatefulWidget {
  const AddWebsiteScreen({super.key});

  @override
  ConsumerState<AddWebsiteScreen> createState() => _AddWebsiteScreenState();
}

class _AddWebsiteScreenState extends ConsumerState<AddWebsiteScreen> {
  _OnboardingStep _step = _OnboardingStep.enterUrl;

  final _urlController = TextEditingController();
  final _urlFocusNode = FocusNode();
  final _nameController = TextEditingController();

  WebsiteMetadata? _metadata;
  String? _fetchError;

  bool _shieldEnabled = true;
  bool _desktopMode = false;
  bool _isIncognito = false;
  bool _isBiometricLocked = false;
  bool _biometricAvailable = false;
  bool _pinShortcut = true;
  bool _isInstalling = false;

  /// Stores category ID (never display name).
  String _selectedCategoryId = '';
  String? _pendingIconPath;

  @override
  void initState() {
    super.initState();
    SystemChannel.isBiometricAvailable().then((available) {
      if (mounted) setState(() => _biometricAvailable = available);
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    _urlFocusNode.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _startFetch() async {
    final raw = _urlController.text.trim();
    if (raw.isEmpty) return;

    setState(() {
      _step = _OnboardingStep.fetching;
      _fetchError = null;
    });

    try {
      final meta = await MetadataFetcher.fetch(raw);
      if (!mounted) return;
      setState(() {
        _metadata = meta;
        _nameController.text = meta.title.isNotEmpty
            ? meta.title
            : _hostLabel(meta.resolvedUrl);
        _step = _OnboardingStep.review;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _fetchError =
            'Could not reach that website. Check the address and your connection.';
        _step = _OnboardingStep.enterUrl;
      });
    }
  }

  String _hostLabel(String url) {
    final host = Uri.tryParse(url)?.host ?? url;
    return host.replaceFirst(RegExp(r'^www\.'), '');
  }

  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 90,
    );
    if (xFile == null || !mounted) return;

    final docs = await getApplicationDocumentsDirectory();
    final iconsDir = Directory('${docs.path}/custom_icons');
    if (!await iconsDir.exists()) await iconsDir.create(recursive: true);
    final fileName = 'new_app_${DateTime.now().millisecondsSinceEpoch}.png';
    final dest = File('${iconsDir.path}/$fileName');
    await File(xFile.path).copy(dest.path);

    // Delete any previously picked unsaved icon
    if (_pendingIconPath != null && _pendingIconPath != dest.path) {
      try {
        final prev = File(_pendingIconPath!);
        if (await prev.exists()) await prev.delete();
      } catch (_) {}
    }

    if (mounted) {
      setState(() => _pendingIconPath = dest.path);
    }
  }

  Future<void> _resetIcon() async {
    final oldPath = _pendingIconPath;
    setState(() => _pendingIconPath = null);
    if (oldPath != null) {
      try {
        final file = File(oldPath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }

  Future<void> _installApp() async {
    final meta = _metadata;
    if (meta == null || _isInstalling) return;
    setState(() => _isInstalling = true);

    final appName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : _hostLabel(meta.resolvedUrl);

    final app = WebApp(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      url: meta.resolvedUrl,
      name: appName,
      faviconUrl: meta.faviconUrl,
      customIconPath: _pendingIconPath ?? '',
      themeColorHex: meta.themeColorHex.isNotEmpty
          ? meta.themeColorHex
          : '#6366F1',
      shieldEnabled: _shieldEnabled,
      desktopMode: _desktopMode,
      isIncognito: _isIncognito,
      isBiometricLocked: _isBiometricLocked,
      shortcutInstalled: false,
      category: _selectedCategoryId,
      lastUsed: DateTime.now(),
    );

    await ref.read(webAppNotifierProvider.notifier).addApp(app);

    if (_pinShortcut) {
      final status = await ShortcutChannel.pinShortcut(
        appId: app.id,
        appName: app.effectiveDisplayName,
        themeColor: app.themeColorHex,
        faviconUrl: app.faviconUrl,
        customIconPath: app.customIconPath,
      );

      if (!mounted) return;
      if (status == 'SUCCESS') {
        await ref
            .read(webAppNotifierProvider.notifier)
            .markShortcutInstalled(app.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Pin request sent for "${app.effectiveDisplayName}". Check your launcher.',
              ),
            ),
          );
        }
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Shortcut Pinning Unavailable'),
            content: Text(
              _shortcutErrorMessage(status, app.effectiveDisplayName),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    }

    if (mounted) {
      context.go('/');
    }
  }

  String _shortcutErrorMessage(String status, String appName) {
    if (status == 'NOT_SUPPORTED') {
      return 'Your launcher does not support pinning home screen shortcuts. '
          'You can still launch "$appName" directly from Web2Dock.';
    }
    if (status == 'FAILED') {
      return 'Your launcher declined the shortcut request. '
          'You can retry anytime from the app menu in Web2Dock.';
    }
    if (status.startsWith('ERROR_')) {
      return 'Shortcut error: ${status.replaceFirst('ERROR_', '')}. '
          'You can retry from the app settings menu.';
    }
    return 'Could not create home screen shortcut ($status).';
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_step) {
      _OnboardingStep.enterUrl => 'Add Website',
      _OnboardingStep.fetching => 'Fetching Site Info…',
      _OnboardingStep.review => 'Customize WebApp',
    };

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(
            _step == _OnboardingStep.review
                ? Icons.arrow_back_rounded
                : Icons.close_rounded,
          ),
          onPressed: () {
            if (_step == _OnboardingStep.review) {
              setState(() => _step = _OnboardingStep.enterUrl);
            } else {
              context.pop();
            }
          },
        ),
        title: Text(title),
      ),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: _step == _OnboardingStep.review
              ? _buildReviewStep(context)
              : _buildUrlStep(context),
        ),
      ),
    );
  }

  Widget _buildUrlStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isFetching = _step == _OnboardingStep.fetching;

    return Padding(
      key: const ValueKey('url_step'),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Text(
            'Turn any website into an app',
            style: textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Web2Dock isolates cookies and storage per app and fetches the site icon and theme color automatically.',
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 28),
          TextField(
            controller: _urlController,
            focusNode: _urlFocusNode,
            enabled: !isFetching,
            autofocus: true,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            decoration: InputDecoration(
              labelText: 'Website URL',
              hintText: 'e.g. wikipedia.org or youtube.com',
              prefixIcon: const Icon(Icons.language_rounded),
              errorText: _fetchError,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _startFetch(),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: isFetching ? null : _startFetch,
              child: isFetching
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Text(
                      'Continue',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildReviewStep(BuildContext context) {
    final meta = _metadata!;
    final themeColor = parseHexColor(meta.themeColorHex);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final categories = ref.watch(webAppNotifierProvider).sortedCategories;

    return SingleChildScrollView(
      key: const ValueKey('review_step'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Column(
                    children: [
                      AppIconAvatar(
                        faviconUrl: meta.faviconUrl,
                        customIconPath: _pendingIconPath ?? '',
                        themeColor: themeColor,
                        size: 64,
                        borderRadius: 16,
                        fallbackLabel: _nameController.text,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _pickFromGallery,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: const Text('Change Icon'),
                      ),
                      if (_pendingIconPath != null)
                        TextButton(
                          onPressed: _resetIcon,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: Text(
                            'Reset',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _nameController,
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'App Name',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          meta.resolvedUrl,
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          Text(
            'CATEGORY',
            style: textTheme.labelSmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('None'),
                selected: _selectedCategoryId.isEmpty,
                onSelected: (_) => setState(() => _selectedCategoryId = ''),
              ),
              for (final cat in categories)
                ChoiceChip(
                  label: Text('${cat.emoji} ${cat.name}'),
                  selected: _selectedCategoryId == cat.id,
                  onSelected: (_) =>
                      setState(() => _selectedCategoryId = cat.id),
                ),
            ],
          ),
          const SizedBox(height: 20),

          Text(
            'APP OPTIONS',
            style: textTheme.labelSmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(Icons.shield_outlined, color: scheme.primary),
                  title: const Text('Web2Dock Shield'),
                  subtitle: const Text('Block ads, pop-ups, and trackers'),
                  value: _shieldEnabled,
                  onChanged: (v) => setState(() => _shieldEnabled = v),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: Icon(
                    Icons.desktop_windows_outlined,
                    color: scheme.secondary,
                  ),
                  title: const Text('Desktop Mode'),
                  subtitle: const Text('Request the desktop site layout'),
                  value: _desktopMode,
                  onChanged: (v) => setState(() => _desktopMode = v),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: Icon(
                    Icons.visibility_off_outlined,
                    color: scheme.tertiary,
                  ),
                  title: const Text('Incognito Session'),
                  subtitle: const Text(
                    'Wipe isolated profile when the app closes',
                  ),
                  value: _isIncognito,
                  onChanged: (v) => setState(() => _isIncognito = v),
                ),
                if (_biometricAvailable) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: Icon(
                      Icons.fingerprint_rounded,
                      color: scheme.primary,
                    ),
                    title: const Text('Biometric Lock'),
                    subtitle: const Text(
                      'Require fingerprint, face, or PIN to open',
                    ),
                    value: _isBiometricLocked,
                    onChanged: (v) => setState(() => _isBiometricLocked = v),
                  ),
                ],
                const Divider(height: 1),
                SwitchListTile(
                  secondary: Icon(
                    Icons.add_to_home_screen_rounded,
                    color: scheme.primary,
                  ),
                  title: const Text('Pin to Home Screen'),
                  subtitle: const Text('Add a launcher icon for quick access'),
                  value: _pinShortcut,
                  onChanged: (v) => setState(() => _pinShortcut = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton.icon(
              onPressed: _isInstalling ? null : _installApp,
              icon: _isInstalling
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_circle_outline_rounded),
              label: Text(
                _isInstalling ? 'Installing…' : 'Add to Web2Dock',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
