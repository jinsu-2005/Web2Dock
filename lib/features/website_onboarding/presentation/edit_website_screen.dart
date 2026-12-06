import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/color_utils.dart';
import '../../../core/widgets/app_icon_avatar.dart';
import '../../website_app/domain/web_app.dart';
import '../../website_app/presentation/web_app_provider.dart';

/// Customizes a WebApp's identity: display name, short card label, URL,
/// category (stored by ID), and custom icon.
class EditWebsiteScreen extends ConsumerStatefulWidget {
  final WebApp app;

  const EditWebsiteScreen({super.key, required this.app});

  @override
  ConsumerState<EditWebsiteScreen> createState() => _EditWebsiteScreenState();
}

class _EditWebsiteScreenState extends ConsumerState<EditWebsiteScreen> {
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _shortNameCtrl;
  late final TextEditingController _urlCtrl;

  late String _selectedCategoryId;
  String? _pendingIconPath;
  bool _iconRemoved = false;
  bool _isSaving = false;
  String? _urlError;

  @override
  void initState() {
    super.initState();
    final app = widget.app;
    _displayNameCtrl = TextEditingController(text: app.effectiveDisplayName);
    _shortNameCtrl = TextEditingController(text: app.customShortName);
    _urlCtrl = TextEditingController(text: app.url);
    _selectedCategoryId = app.category;
  }

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    _shortNameCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  String get _effectiveIconPath {
    if (_iconRemoved) return '';
    return _pendingIconPath ?? widget.app.customIconPath;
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

    final destPath = await _copyToPrivate(xFile.path);
    if (_pendingIconPath != null && _pendingIconPath != destPath) {
      try {
        final prev = File(_pendingIconPath!);
        if (await prev.exists()) await prev.delete();
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _pendingIconPath = destPath;
        _iconRemoved = false;
      });
    }
  }

  Future<String> _copyToPrivate(String sourcePath) async {
    final docs = await getApplicationDocumentsDirectory();
    final iconsDir = Directory('${docs.path}/custom_icons');
    if (!await iconsDir.exists()) await iconsDir.create(recursive: true);
    final fileName =
        '${widget.app.id}_${DateTime.now().millisecondsSinceEpoch}.png';
    final dest = File('${iconsDir.path}/$fileName');
    await File(sourcePath).copy(dest.path);
    return dest.path;
  }

  Future<void> _resetIcon() async {
    final unsaved = _pendingIconPath;
    setState(() {
      _pendingIconPath = null;
      _iconRemoved = true;
    });
    if (unsaved != null) {
      try {
        final f = File(unsaved);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;

    final rawUrl = _urlCtrl.text.trim();
    final normalizedUrl =
        rawUrl.startsWith('http://') || rawUrl.startsWith('https://')
        ? rawUrl
        : 'https://$rawUrl';
    final parsed = Uri.tryParse(normalizedUrl);
    if (parsed == null || parsed.host.isEmpty) {
      setState(() => _urlError = 'Enter a valid http:// or https:// address.');
      return;
    }

    setState(() {
      _urlError = null;
      _isSaving = true;
    });

    final displayName = _displayNameCtrl.text.trim();
    final shortName = _shortNameCtrl.text.trim();

    final updated = widget.app.copyWith(
      url: normalizedUrl,
      customDisplayName: displayName == widget.app.name ? '' : displayName,
      customShortName: shortName,
      customIconPath: _effectiveIconPath,
      category: _selectedCategoryId,
    );

    await ref.read(webAppNotifierProvider.notifier).updateApp(updated);

    if (mounted) {
      setState(() => _isSaving = false);
      Navigator.of(context).pop(updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final themeColor = parseHexColor(widget.app.themeColorHex);
    final categories = ref.watch(webAppNotifierProvider).sortedCategories;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Customize App'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonal(
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Column(
                children: [
                  AppIconAvatar(
                    faviconUrl: widget.app.faviconUrl,
                    customIconPath: _effectiveIconPath,
                    themeColor: themeColor,
                    size: 92,
                    borderRadius: 24,
                    fallbackLabel: _displayNameCtrl.text,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _pickFromGallery,
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 18,
                        ),
                        label: const Text('Choose Icon'),
                      ),
                      if (_effectiveIconPath.isNotEmpty)
                        TextButton.icon(
                          onPressed: _resetIcon,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Reset'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            TextField(
              controller: _displayNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Display Name',
                helperText: 'Shown in the session toolbar and app settings.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _shortNameCtrl,
              maxLength: 20,
              decoration: const InputDecoration(
                labelText: 'Short Card Label (optional)',
                hintText: 'e.g. Docs',
                helperText:
                    'Optional compact label for home grid cards and shortcuts.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Start URL',
                prefixIcon: const Icon(Icons.link_rounded),
                errorText: _urlError,
                border: const OutlineInputBorder(),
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
            const SizedBox(height: 24),

            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Original title: ${widget.app.name}\nProfile ID: ${widget.app.id}',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
