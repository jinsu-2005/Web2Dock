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
      id: (json['id'] as String? ?? '').trim(),
      title: (json['title'] as String? ?? json['name'] as String? ?? 'Uncategorized')
          .trim(),
      emoji: (json['emoji'] as String? ?? '🌐').trim(),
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
  final String? description;
  final String? scheduleUrl;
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
    this.description,
    this.scheduleUrl,
    required this.categoryId,
    this.badges = const [],
    this.priority = 0,
    this.isFeatured = false,
    this.sourceFeed = 'built-in',
  });

  bool get isFromExternalFeed => sourceFeed != 'built-in';

  factory LibraryAppConfig.fromJson(
    Map<String, dynamic> json, {
    String sourceFeed = 'built-in',
  }) {
    final rawDesc = (json['description'] as String?)?.trim();
    final rawSchedule = (json['scheduleUrl'] as String?)?.trim();
    return LibraryAppConfig(
      id: (json['id'] as String? ?? '').trim(),
      primaryUrl: (json['primaryUrl'] as String? ?? json['url'] as String? ?? '')
          .trim(),
      mirrors: (json['mirrors'] as List<dynamic>?)
              ?.map((e) => e.toString().trim())
              .where((u) => u.isNotEmpty)
              .toList() ??
          const [],
      nameOverride:
          (json['name'] as String? ?? json['nameOverride'] as String?)?.trim(),
      faviconOverride: (json['faviconOverride'] as String?)?.trim(),
      description: rawDesc != null && rawDesc.isNotEmpty ? rawDesc : null,
      scheduleUrl:
          rawSchedule != null && rawSchedule.isNotEmpty ? rawSchedule : null,
      categoryId: (json['categoryId'] as String? ?? 'general').trim(),
      badges: (json['badges'] as List<dynamic>?)
              ?.map((e) => e.toString().trim())
              .where((b) => b.isNotEmpty)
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
        if (description != null) 'description': description,
        if (scheduleUrl != null) 'scheduleUrl': scheduleUrl,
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

/// Metadata for a user-added external catalog (either a subscribed remote JSON
/// URL or a locally imported JSON catalog file).
class CatalogFeedSource {
  final String id;
  final String name;
  final String url;
  final bool isLocal;
  final bool enabled;
  final String description;
  final String author;
  final int appCount;
  final int categoryCount;
  final DateTime? lastSyncedAt;
  final String? lastError;

  const CatalogFeedSource({
    required this.id,
    required this.name,
    this.url = '',
    this.isLocal = false,
    this.enabled = true,
    this.description = '',
    this.author = '',
    this.appCount = 0,
    this.categoryCount = 0,
    this.lastSyncedAt,
    this.lastError,
  });

  CatalogFeedSource copyWith({
    String? id,
    String? name,
    String? url,
    bool? isLocal,
    bool? enabled,
    String? description,
    String? author,
    int? appCount,
    int? categoryCount,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) {
    return CatalogFeedSource(
      id: id ?? this.id,
      name: name ?? this.name,
      url: url ?? this.url,
      isLocal: isLocal ?? this.isLocal,
      enabled: enabled ?? this.enabled,
      description: description ?? this.description,
      author: author ?? this.author,
      appCount: appCount ?? this.appCount,
      categoryCount: categoryCount ?? this.categoryCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'isLocal': isLocal,
        'enabled': enabled,
        'description': description,
        'author': author,
        'appCount': appCount,
        'categoryCount': categoryCount,
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
        if (lastError != null) 'lastError': lastError,
      };

  factory CatalogFeedSource.fromJson(Map<String, dynamic> json) =>
      CatalogFeedSource(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? 'Custom Catalog',
        url: json['url'] as String? ?? '',
        isLocal: json['isLocal'] as bool? ?? false,
        enabled: json['enabled'] as bool? ?? true,
        description: json['description'] as String? ?? '',
        author: json['author'] as String? ?? '',
        appCount: (json['appCount'] as num?)?.toInt() ?? 0,
        categoryCount: (json['categoryCount'] as num?)?.toInt() ?? 0,
        lastSyncedAt: json['lastSyncedAt'] != null
            ? DateTime.tryParse(json['lastSyncedAt'] as String)
            : null,
        lastError: json['lastError'] as String?,
      );
}

class CatalogDocument {
  final int schemaVersion;
  final String name;
  final String description;
  final String author;
  final String homepage;
  final String updatedAt;
  final String sourceFeed;
  final List<LibraryCategoryConfig> categories;
  final List<LibraryAppConfig> apps;

  const CatalogDocument({
    this.schemaVersion = 2,
    this.name = 'Web2Dock Catalog',
    this.description = '',
    this.author = '',
    this.homepage = '',
    this.updatedAt = '',
    this.sourceFeed = 'built-in',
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
    return CatalogDocument(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      name: (json['name'] as String? ?? 'Custom Catalog').trim(),
      description: (json['description'] as String? ?? '').trim(),
      author: (json['author'] as String? ?? '').trim(),
      homepage: (json['homepage'] as String? ?? '').trim(),
      updatedAt: (json['updatedAt'] as String? ?? '').trim(),
      sourceFeed: sourceFeed,
      categories: cats,
      apps: apps,
    );
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'name': name,
        if (description.isNotEmpty) 'description': description,
        if (author.isNotEmpty) 'author': author,
        if (homepage.isNotEmpty) 'homepage': homepage,
        if (updatedAt.isNotEmpty) 'updatedAt': updatedAt,
        'categories': categories.map((c) => c.toJson()).toList(),
        'apps': apps.map((a) => a.toJson()).toList(),
      };
}
