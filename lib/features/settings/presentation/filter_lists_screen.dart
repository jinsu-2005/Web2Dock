import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../platform/shield_channel.dart';
import '../../shield/data/filter_list_manager.dart';
import 'app_settings_provider.dart';

class FilterListsScreen extends ConsumerStatefulWidget {
  const FilterListsScreen({super.key});

  @override
  ConsumerState<FilterListsScreen> createState() => _FilterListsScreenState();
}

class _FilterListsScreenState extends ConsumerState<FilterListsScreen> {
  bool _isUpdating = false;
  ShieldStats _stats = const ShieldStats();

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final s = await ShieldChannel.getStats();
    if (mounted) setState(() => _stats = s);
  }

  Future<void> _syncNow({bool force = false}) async {
    if (_isUpdating) return;
    setState(() => _isUpdating = true);
    try {
      final settings = ref.read(appSettingsProvider);
      final stats = await FilterListManager.syncWithEngine(
        settings,
        forceDownload: force,
      );
      await ref.read(appSettingsProvider.notifier).markFilterListsUpdated();
      if (!mounted) return;
      setState(() => _stats = stats);
      showAppToast(
        context,
        '${stats.networkRules} rules active (${stats.loadedFiles} lists).',
      );
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  Future<void> _toggleBuiltIn(String id, bool enabled) async {
    final settings = ref.read(appSettingsProvider);
    final enabledSet = settings.enabledFilterLists.toSet();
    final disabledSet = settings.disabledFilterLists.toSet();
    if (enabled) {
      enabledSet.add(id);
      disabledSet.remove(id);
    } else {
      disabledSet.add(id);
      enabledSet.remove(id);
    }
    await ref
        .read(appSettingsProvider.notifier)
        .updateSettings(
          settings.copyWith(
            enabledFilterLists: enabledSet.toList(),
            disabledFilterLists: disabledSet.toList(),
          ),
        );
    await _syncNow();
  }

  Future<void> _toggleCustom(int index, bool enabled) async {
    final settings = ref.read(appSettingsProvider);
    final custom = List<Map<String, dynamic>>.from(settings.customFilterLists);
    if (index < 0 || index >= custom.length) return;
    custom[index] = {...custom[index], 'enabled': enabled};
    await ref
        .read(appSettingsProvider.notifier)
        .updateSettings(settings.copyWith(customFilterLists: custom));
    await _syncNow();
  }

  Future<void> _deleteCustom(int index) async {
    final settings = ref.read(appSettingsProvider);
    final custom = List<Map<String, dynamic>>.from(settings.customFilterLists);
    if (index < 0 || index >= custom.length) return;
    custom.removeAt(index);
    await ref
        .read(appSettingsProvider.notifier)
        .updateSettings(settings.copyWith(customFilterLists: custom));
    await _syncNow();
  }

  Future<void> _showAddCustomDialog() async {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Filter List'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Filter URL',
                hintText: 'https://example.com/filter.txt',
                border: OutlineInputBorder(),
              ),
            ),
          ],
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

    final name = nameCtrl.text.trim();
    final url = urlCtrl.text.trim();
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      nameCtrl.dispose();
      urlCtrl.dispose();
    });

    if (submitted == true && url.startsWith('http')) {
      final settings = ref.read(appSettingsProvider);
      final custom = List<Map<String, dynamic>>.from(settings.customFilterLists)
        ..add({
          'id': 'custom_${DateTime.now().millisecondsSinceEpoch}',
          'name': name.isNotEmpty ? name : url,
          'url': url,
          'enabled': true,
        });
      await ref
          .read(appSettingsProvider.notifier)
          .updateSettings(settings.copyWith(customFilterLists: custom));
      await _syncNow(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final effective = FilterListManager.resolveEffectiveLists(settings);
    final builtIn = effective.where((l) => !l.isCustom).toList();
    final custom = settings.customFilterLists;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Filter Lists',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton.icon(
            onPressed: _isUpdating ? null : () => _syncNow(force: true),
            icon: _isUpdating
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Update'),
          ),
          IconButton(
            tooltip: 'Add custom list',
            icon: const Icon(Icons.add_rounded),
            onPressed: _showAddCustomDialog,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.shield_rounded,
                      color: Color(0xFF22C55E),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_stats.networkRules} network • ${_stats.cosmeticRules} cosmetic',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                        Text(
                          '${_stats.loadedFiles} active lists',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'BUILT-IN',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: scheme.primary,
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < builtIn.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 16),
                  SwitchListTile(
                    title: Text(
                      builtIn[i].name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      builtIn[i].description,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    value: builtIn[i].enabled,
                    onChanged: (v) => _toggleBuiltIn(builtIn[i].id, v),
                  ),
                ],
              ],
            ),
          ),
          if (custom.isNotEmpty) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'CUSTOM',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: scheme.primary,
                ),
              ),
            ),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < custom.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 16),
                    SwitchListTile(
                      title: Text(
                        (custom[i]['name'] as String?) ?? 'List ${i + 1}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        (custom[i]['url'] as String?) ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      value: custom[i]['enabled'] == true,
                      secondary: IconButton(
                        tooltip: 'Remove list',
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: scheme.error,
                        ),
                        onPressed: () => _deleteCustom(i),
                      ),
                      onChanged: (v) => _toggleCustom(i, v),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
