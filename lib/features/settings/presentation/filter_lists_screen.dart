import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../platform/shield_channel.dart';
import '../../shield/data/filter_list_manager.dart';
import '../../shield/data/filter_list_urls.dart';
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
      final stats = await FilterListManager.syncWithEngine(settings, forceDownload: force);
      await ref.read(appSettingsProvider.notifier).markFilterListsUpdated();
      if (!mounted) return;
      setState(() => _stats = stats);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Loaded ${stats.networkRules} network & ${stats.cosmeticRules} cosmetic rules (${stats.loadedFiles} lists).',
          ),
        ),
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
    await ref.read(appSettingsProvider.notifier).updateSettings(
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
        title: const Text('Add Custom Filter List'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'List Name',
                hintText: 'e.g. AdGuard Annoyances',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'ABP / uBO Filter List URL',
                hintText: 'https://example.com/filter.txt',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
        ],
      ),
    );

    final name = nameCtrl.text.trim();
    final url = urlCtrl.text.trim();
    nameCtrl.dispose();
    urlCtrl.dispose();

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
        title: const Text('Shield Filter Lists'),
        actions: [
          TextButton.icon(
            onPressed: _isUpdating ? null : () => _syncNow(force: true),
            icon: _isUpdating
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
            label: const Text('Update'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddCustomDialog,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Custom List'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.shield_rounded, size: 32, color: scheme.primary),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_stats.networkRules} network • ${_stats.cosmeticRules} cosmetic rules',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Lists are fetched on demand at runtime (not bundled in APK).',
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Text(
              'BUILT-IN LISTS',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
            ),
          ),
          for (final FilterList list in builtIn)
            SwitchListTile(
              title: Text(list.name),
              subtitle: Text('${list.description}\nLicense: ${list.license}'),
              isThreeLine: true,
              value: list.enabled,
              onChanged: (v) => _toggleBuiltIn(list.id, v),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text(
              'CUSTOM LISTS',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
            ),
          ),
          if (custom.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Text(
                'No custom filter lists added yet. Tap "Custom List" to subscribe to any ABP/uBO URL.',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
              ),
            )
          else
            for (var i = 0; i < custom.length; i++)
              SwitchListTile(
                title: Text((custom[i]['name'] as String?) ?? 'Custom List ${i + 1}'),
                subtitle: Text(
                  (custom[i]['url'] as String?) ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                value: custom[i]['enabled'] == true,
                secondary: IconButton(
                  tooltip: 'Remove list',
                  icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
                  onPressed: () => _deleteCustom(i),
                ),
                onChanged: (v) => _toggleCustom(i, v),
              ),
        ],
      ),
    );
  }
}
