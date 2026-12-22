import 'dart:convert';

/// Represents a category that organizes WebApps in Web2Dock.
/// Apps reference categories by [id] (never by mutable display name).
class WebAppCategory {
  final String id;
  final String name;
  final String emoji;
  final int sortOrder;

  const WebAppCategory({
    required this.id,
    required this.name,
    required this.emoji,
    this.sortOrder = 0,
  });

  WebAppCategory copyWith({
    String? id,
    String? name,
    String? emoji,
    int? sortOrder,
  }) {
    return WebAppCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      emoji: emoji ?? this.emoji,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'sortOrder': sortOrder,
      };

  factory WebAppCategory.fromJson(Map<String, dynamic> json) => WebAppCategory(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? 'General',
        emoji: _sanitizeEmoji(json['emoji'] as String? ?? '📁'),
        sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      );

  static String _sanitizeEmoji(String raw) {
    // Fix legacy mojibake strings like "dYZO" from v1.0.x installs
    if (raw.isEmpty || raw.startsWith('dY')) return '📁';
    return raw;
  }

  static List<WebAppCategory> listFromJson(String raw) {
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(WebAppCategory.fromJson)
          .where((c) => c.id.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static String listToJson(List<WebAppCategory> categories) {
    return jsonEncode(categories.map((c) => c.toJson()).toList());
  }

  static const List<WebAppCategory> defaults = [
    WebAppCategory(id: 'streaming', name: 'Video & Streaming', emoji: '🍿', sortOrder: 0),
    WebAppCategory(id: 'anime', name: 'Anime & Manga', emoji: '🎬', sortOrder: 1),
    WebAppCategory(id: 'music', name: 'Music & Audio', emoji: '🎧', sortOrder: 2),
    WebAppCategory(id: 'social', name: 'Social & News', emoji: '💬', sortOrder: 3),
    WebAppCategory(id: 'tools', name: 'AI & Tools', emoji: '⚡', sortOrder: 4),
    WebAppCategory(id: 'learning', name: 'Reading & Learning', emoji: '📚', sortOrder: 5),
    WebAppCategory(id: 'productivity', name: 'Productivity', emoji: '🗂️', sortOrder: 6),
    WebAppCategory(id: 'games', name: 'Games & Fun', emoji: '🎮', sortOrder: 7),
    WebAppCategory(id: 'general', name: 'General', emoji: '🌐', sortOrder: 8),
  ];
}
