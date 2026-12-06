import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../website_app/presentation/web_app_provider.dart';
import '../../domain/web_app_category.dart';

/// Bottom sheet for adding, renaming, and deleting app categories.
class CategoryManagerSheet extends ConsumerWidget {
  const CategoryManagerSheet({super.key});

  static const _presetEmojis = [
    '🌐',
    '🎬',
    '🎵',
    '📚',
    '📰',
    '💬',
    '💼',
    '🎮',
    '🛒',
    '⚡',
    '🔒',
    '📁',
  ];

  Future<void> _showCategoryEditor(
    BuildContext context,
    WidgetRef ref, {
    WebAppCategory? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    var selectedEmoji = existing?.emoji ?? '📁';

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: Text(existing == null ? 'New Category' : 'Edit Category'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Category Name',
                      hintText: 'e.g. Productivity',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Icon',
                    style: Theme.of(ctx).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final emoji in _presetEmojis)
                        ChoiceChip(
                          label: Text(emoji, style: const TextStyle(fontSize: 16)),
                          selected: selectedEmoji == emoji,
                          onSelected: (_) =>
                              setDialogState(() => selectedEmoji = emoji),
                        ),
                    ],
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
                child: Text(existing == null ? 'Create' : 'Save'),
              ),
            ],
          ),
        ),
      );

      if (confirmed != true) return;
      final trimmed = nameCtrl.text.trim();
      if (trimmed.isEmpty) return;

      final notifier = ref.read(webAppNotifierProvider.notifier);
      if (existing == null) {
        await notifier.addCategory(trimmed, selectedEmoji);
      } else {
        await notifier.renameCategory(existing.id, trimmed, selectedEmoji);
      }
    } finally {
      nameCtrl.dispose();
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    WebAppCategory category,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${category.name}"?'),
        content: const Text(
          'Apps assigned to this category will stay installed and become uncategorized.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(webAppNotifierProvider.notifier).removeCategory(category.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(webAppNotifierProvider).sortedCategories;
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  'Manage Categories',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                FilledButton.tonalIcon(
                  onPressed: () => _showCategoryEditor(context, ref),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: categories.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (ctx, i) {
                  final cat = categories[i];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Text(cat.emoji, style: const TextStyle(fontSize: 22)),
                    title: Text(cat.name),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit category',
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          onPressed: () =>
                              _showCategoryEditor(context, ref, existing: cat),
                        ),
                        IconButton(
                          tooltip: 'Delete category',
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 20,
                            color: scheme.error,
                          ),
                          onPressed: () => _confirmDelete(context, ref, cat),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
