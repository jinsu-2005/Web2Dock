enum CatalogHealthStatus { unknown, checking, healthy, redirected, unreachable }

class LibraryCategoryConfig {
  final String id;
  final String title;
  final String emoji;
  final int sortOrder;

  const LibraryCategoryConfig({
    required this.id,
    required this.title,
    this.emoji = '🌐',
    required this.sortOrder,
  });

  factory LibraryCategoryConfig.fromJson(Map<String, dynamic> json) {
    return LibraryCategoryConfig(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Uncategorized',
      emoji: json['emoji'] as String? ?? '🌐',
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'emoji': emoji,
        'sortOrder': sortOrder,
      };
}

class LibraryAppConfig {
  final String id;
  final String primaryUrl;
  final List<String> mirrors;
  final String? nameOverride;
  final String? faviconOverride;
  final String categoryId;
  final List<String> badges;
  final int priority;
  final bool isFeatured;
  final String sourceFeed;

  const LibraryAppConfig({
    required this.id,
    required this.primaryUrl,
    this.mirrors = const [],
    this.nameOverride,
    this.faviconOverride,
    required this.categoryId,
    this.badges = const [],
    this.priority = 0,
    this.isFeatured = false,
    this.sourceFeed = 'built-in',
  });

  factory LibraryAppConfig.fromJson(
    Map<String, dynamic> json, {
    String sourceFeed = 'built-in',
  }) {
    return LibraryAppConfig(
      id: json['id'] as String? ?? '',
      primaryUrl: json['primaryUrl'] as String? ?? '',
      mirrors: (json['mirrors'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .where((u) => u.isNotEmpty)
              .toList() ??
          const [],
      nameOverride: json['name'] as String? ?? json['nameOverride'] as String?,
      faviconOverride: json['faviconOverride'] as String?,
      categoryId: json['categoryId'] as String? ?? 'general',
      badges: (json['badges'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      priority: (json['priority'] as num?)?.toInt() ?? 0,
      isFeatured: json['isFeatured'] as bool? ?? false,
      sourceFeed: sourceFeed,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'primaryUrl': primaryUrl,
        'mirrors': mirrors,
        if (nameOverride != null) 'name': nameOverride,
        if (faviconOverride != null) 'faviconOverride': faviconOverride,
        'categoryId': categoryId,
        'badges': badges,
        'priority': priority,
        'isFeatured': isFeatured,
      };
}

class LibraryAppMetadata {
  final String resolvedUrl;
  final String title;
  final String faviconUrl;
  final String themeColorHex;
  final CatalogHealthStatus health;
  final int? lastHttpStatus;
  final DateTime? lastCheckedAt;

  const LibraryAppMetadata({
    required this.resolvedUrl,
    required this.title,
    required this.faviconUrl,
    required this.themeColorHex,
    this.health = CatalogHealthStatus.unknown,
    this.lastHttpStatus,
    this.lastCheckedAt,
  });

  LibraryAppMetadata copyWith({
    String? resolvedUrl,
    String? title,
    String? faviconUrl,
    String? themeColorHex,
    CatalogHealthStatus? health,
    int? lastHttpStatus,
    DateTime? lastCheckedAt,
  }) {
    return LibraryAppMetadata(
      resolvedUrl: resolvedUrl ?? this.resolvedUrl,
      title: title ?? this.title,
      faviconUrl: faviconUrl ?? this.faviconUrl,
      themeColorHex: themeColorHex ?? this.themeColorHex,
      health: health ?? this.health,
      lastHttpStatus: lastHttpStatus ?? this.lastHttpStatus,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'resolvedUrl': resolvedUrl,
        'title': title,
        'faviconUrl': faviconUrl,
        'themeColorHex': themeColorHex,
        'health': health.name,
        'lastHttpStatus': lastHttpStatus,
        'lastCheckedAt': lastCheckedAt?.toIso8601String(),
      };

  factory LibraryAppMetadata.fromJson(Map<String, dynamic> json) =>
      LibraryAppMetadata(
        resolvedUrl: json['resolvedUrl'] as String? ?? '',
        title: json['title'] as String? ?? '',
        faviconUrl: json['faviconUrl'] as String? ?? '',
        themeColorHex: json['themeColorHex'] as String? ?? '#6366F1',
        health: CatalogHealthStatus.values.firstWhere(
          (e) => e.name == json['health'],
          orElse: () => CatalogHealthStatus.unknown,
        ),
        lastHttpStatus: (json['lastHttpStatus'] as num?)?.toInt(),
        lastCheckedAt: json['lastCheckedAt'] != null
            ? DateTime.tryParse(json['lastCheckedAt'] as String)
            : null,
      );
}

class LibraryAppRuntime {
  final LibraryAppConfig config;
  final LibraryAppMetadata metadata;

  const LibraryAppRuntime({
    required this.config,
    required this.metadata,
  });
}

class CatalogDocument {
  final List<LibraryCategoryConfig> categories;
  final List<LibraryAppConfig> apps;

  const CatalogDocument({
    required this.categories,
    required this.apps,
  });

  factory CatalogDocument.fromJson(
    Map<String, dynamic> json, {
    String sourceFeed = 'built-in',
  }) {
    final cats = (json['categories'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(LibraryCategoryConfig.fromJson)
            .where((c) => c.id.isNotEmpty)
            .toList() ??
        const [];
    final apps = (json['apps'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map((e) => LibraryAppConfig.fromJson(e, sourceFeed: sourceFeed))
            .where((a) => a.id.isNotEmpty && a.primaryUrl.isNotEmpty)
            .toList() ??
        const [];
    return CatalogDocument(categories: cats, apps: apps);
  }
}
