import 'package:flutter/material.dart';
import '../../../platform/web_engine_channel.dart';

/// Bottom sheet displaying all requests blocked by Web2Dock Shield in the active
/// session with 1-tap host whitelisting to instantly fix any false positive.
class BlockedRequestsSheet extends StatefulWidget {
  final WebEngineChannel channel;
  final bool shieldEnabled;
  final List<String> whitelistedHosts;
  final ValueChanged<bool> onToggleShield;
  final ValueChanged<String> onWhitelistHost;
  final ValueChanged<String> onRemoveWhitelistedHost;

  const BlockedRequestsSheet({
    super.key,
    required this.channel,
    required this.shieldEnabled,
    required this.whitelistedHosts,
    required this.onToggleShield,
    required this.onWhitelistHost,
    required this.onRemoveWhitelistedHost,
  });

  @override
  State<BlockedRequestsSheet> createState() => _BlockedRequestsSheetState();
}

class _BlockedRequestsSheetState extends State<BlockedRequestsSheet> {
  List<BlockedRequestItem> _items = const [];
  bool _loading = true;
  late bool _shieldEnabled;
  late List<String> _whitelisted;

  @override
  void initState() {
    super.initState();
    _shieldEnabled = widget.shieldEnabled;
    _whitelisted = List<String>.from(widget.whitelistedHosts);
    _load();
  }

  Future<void> _load() async {
    final list = await widget.channel.getBlockedRequests();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final groupedCounts = <String, int>{};
    for (final item in _items) {
      if (item.host.isNotEmpty) {
        groupedCounts[item.host] = (groupedCounts[item.host] ?? 0) + 1;
      }
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  children: [
                    Icon(
                      _shieldEnabled ? Icons.shield_rounded : Icons.shield_outlined,
                      color: _shieldEnabled ? Colors.greenAccent.shade400 : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Web2Dock Shield',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          Text(
                            '${_items.length} recent requests blocked across ${groupedCounts.length} hosts',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _shieldEnabled,
                      onChanged: (v) {
                        setState(() => _shieldEnabled = v);
                        widget.onToggleShield(v);
                      },
                    ),
                  ],
                ),
              ),
              if (_whitelisted.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _whitelisted.map((host) {
                        return InputChip(
                          label: Text(host, style: const TextStyle(fontSize: 12)),
                          avatar: const Icon(Icons.check_circle_outline, size: 16),
                          onDeleted: () {
                            setState(() => _whitelisted.remove(host));
                            widget.onRemoveWhitelistedHost(host);
                          },
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
              const Divider(height: 1),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _items.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                _shieldEnabled
                                    ? 'No blocked requests yet on this session.'
                                    : 'Shield is turned off for this app.',
                                style: TextStyle(color: scheme.onSurfaceVariant),
                              ),
                            ),
                          )
                        : ListView.separated(
                            controller: scrollCtrl,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            itemCount: _items.length,
                            separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
                            itemBuilder: (context, index) {
                              final item = _items[index];
                              final alreadyAllowed = _whitelisted.contains(item.host);
                              return ListTile(
                                dense: true,
                                title: Text(
                                  item.host.isNotEmpty ? item.host : item.url,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  '${item.resourceType} • ${item.reason}\n${item.url}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                trailing: item.host.isEmpty
                                    ? null
                                    : TextButton(
                                        onPressed: alreadyAllowed
                                            ? null
                                            : () {
                                                setState(() => _whitelisted.add(item.host));
                                                widget.onWhitelistHost(item.host);
                                              },
                                        child: Text(alreadyAllowed ? 'Allowed' : 'Allow'),
                                      ),
                              );
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }
}
