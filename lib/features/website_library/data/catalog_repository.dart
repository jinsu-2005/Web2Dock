import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/app_logger.dart';
import '../../../platform/metadata_fetcher.dart';
import '../domain/library_models.dart';

class CatalogParseResult {
  final CatalogDocument document;
  final List<String> warnings;

  const CatalogParseResult({
    required this.document,
    this.warnings = const [],
  });
}

class CatalogFetchResult {
  final CatalogDocument? document;
  final String normalizedUrl;
  final String? error;
  final List<String> warnings;

  const CatalogFetchResult({
    this.document,
    required this.normalizedUrl,
    this.error,
    this.warnings = const [],
  });

  bool get isSuccess => document != null && error == null;
}

/// Loads Web2Dock's built-in starter catalog plus any user-subscribed external
/// JSON catalog feeds or locally imported JSON catalogs, with validation,
/// offline caching, and throttled health probing with automatic mirror failover.
class CatalogRepository {
  static const String _builtInAssetPath = 'assets/catalog/default_catalog.json';
  static const String _payloadPrefix = 'web2dock_catalog_payload_';
  static const int maxFeedBytes = 2 * 1024 * 1024; // 2 MB safeguard

  static Future<CatalogDocument> loadBuiltInCatalog() async {
    try {
      final raw = await rootBundle.loadString(_builtInAssetPath);
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return CatalogDocument.fromJson(decoded, sourceFeed: 'built-in');
    } catch (e, st) {
      AppLogger.error(
        'CatalogRepository',
        'Failed to load built-in catalog',
        e,
        st,
      );
      return const CatalogDocument(categories: [], apps: []);
    }
  }

  /// Normalizes user-pasted catalog feed URLs so common GitHub/Gist web links
  /// automatically resolve to raw JSON endpoints.
  static String? normalizeFeedUrl(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;

    var candidate = trimmed;
    if (!candidate.contains('://')) {
      candidate = 'https://$candidate';
    }

    final uri = Uri.tryParse(candidate);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return null;
    }

    // Convert https://github.com/{owner}/{repo}/blob/{ref}/{path}
    // -> https://raw.githubusercontent.com/{owner}/{repo}/{ref}/{path}
    if (uri.host.toLowerCase() == 'github.com') {
      final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segs.length >= 5 && segs[2] == 'blob') {
        final owner = segs[0];
        final repo = segs[1];
        final rest = segs.sublist(3).join('/');
        return 'https://raw.githubusercontent.com/$owner/$repo/$rest';
      }
      // Convert https://github.com/{owner}/{repo}/tree/{branch} -> .../catalog.json
      if (segs.length == 4 && segs[2] == 'tree') {
        return 'https://raw.githubusercontent.com/${segs[0]}/${segs[1]}/${segs[3]}/catalog.json';
      }
      // Convert https://github.com/{owner}/{repo} -> .../main/catalog.json
      if (segs.length == 2) {
        return 'https://raw.githubusercontent.com/${segs[0]}/${segs[1]}/main/catalog.json';
      }
    }

    // Convert https://gist.github.com/{user}/{gistId} -> raw URL
    if (uri.host.toLowerCase() == 'gist.github.com' &&
        uri.pathSegments.length == 2) {
      return 'https://gist.githubusercontent.com/${uri.pathSegments[0]}/${uri.pathSegments[1]}/raw';
    }

    return uri.toString();
  }

  /// Builds resilient fetch candidates for a normalized feed URL.
  /// For GitHub raw URLs (which some ISPs throttle or block), automatically
  /// tries GitHub Contents API (`v3.raw`, instant latest commit) and jsDelivr CDN
  /// before falling back to `raw.githubusercontent.com`.
  static List<({String url, Map<String, String> headers})>
      buildFeedFetchCandidates(String normalizedUrl) {
    final uri = Uri.tryParse(normalizedUrl);
    if (uri != null &&
        uri.host.toLowerCase() == 'raw.githubusercontent.com' &&
        uri.pathSegments.length >= 4) {
      final owner = uri.pathSegments[0];
      final repo = uri.pathSegments[1];
      final branch = uri.pathSegments[2];
      final path = uri.pathSegments.sublist(3).join('/');
      return [
        (
          url:
              'https://api.github.com/repos/$owner/$repo/contents/$path?ref=$branch',
          headers: const {
            'User-Agent': 'Web2Dock/2.0 CatalogFetcher',
            'Accept': 'application/vnd.github.v3.raw',
          },
        ),
        (
          url: 'https://cdn.jsdelivr.net/gh/$owner/$repo@$branch/$path',
          headers: const {
            'User-Agent': 'Web2Dock/2.0 CatalogFetcher',
            'Accept': 'application/json, text/plain, */*',
          },
        ),
        (
          url: normalizedUrl,
          headers: const {
            'User-Agent': 'Web2Dock/2.0 CatalogFetcher',
            'Accept': 'application/json, text/plain, */*',
          },
        ),
      ];
    }

    return [
      (
        url: normalizedUrl,
        headers: const {
          'User-Agent': 'Web2Dock/2.0 CatalogFetcher',
          'Accept': 'application/json, text/plain, */*',
        },
      ),
    ];
  }

  /// Parses and validates a Web2Dock Catalog JSON payload (schema v1 or v2).
  /// Filters out non-HTTP(S) entries and deduplicates IDs safely.
  static CatalogParseResult parseAndValidateCatalogJson(
    String rawJson, {
    required String sourceFeed,
    String? fallbackName,
  }) {
    if (rawJson.trim().isEmpty) {
      throw const FormatException('Catalog JSON is empty.');
    }
    if (rawJson.length > maxFeedBytes) {
      throw const FormatException('Catalog JSON exceeds the 2 MB size limit.');
    }

    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Catalog root must be a JSON object.');
    }
    if (decoded['apps'] is! List) {
      throw const FormatException('Catalog JSON must contain an "apps" array.');
    }

    final rawDoc = CatalogDocument.fromJson(decoded, sourceFeed: sourceFeed);
    final warnings = <String>[];

    // Deduplicate categories
    final seenCats = <String>{};
    final validCategories = <LibraryCategoryConfig>[];
    for (final cat in rawDoc.categories) {
      if (cat.id.isEmpty || !seenCats.add(cat.id)) continue;
      validCategories.add(cat);
    }

    // Validate & deduplicate apps
    final seenApps = <String>{};
    final validApps = <LibraryAppConfig>[];
    for (final app in rawDoc.apps) {
      if (app.id.isEmpty || !seenApps.add(app.id)) {
        warnings.add('Skipped duplicate or empty app id "${app.id}".');
        continue;
      }
      if (!_isValidHttpUrl(app.primaryUrl)) {
        warnings.add('Skipped "${app.id}" due to invalid URL.');
        continue;
      }
      final validMirrors = app.mirrors.where(_isValidHttpUrl).toList();
      final validSchedule =
          app.scheduleUrl != null && _isValidHttpUrl(app.scheduleUrl!)
              ? app.scheduleUrl
              : null;

      validApps.add(
        LibraryAppConfig(
          id: app.id,
          primaryUrl: app.primaryUrl,
          mirrors: validMirrors,
          nameOverride: app.nameOverride,
          faviconOverride:
              app.faviconOverride != null && _isValidHttpUrl(app.faviconOverride!)
                  ? app.faviconOverride
                  : null,
          description: app.description,
          scheduleUrl: validSchedule,
          categoryId: app.categoryId.isEmpty ? 'general' : app.categoryId,
          badges: app.badges,
          priority: app.priority,
          isFeatured: app.isFeatured,
          sourceFeed: sourceFeed,
        ),
      );
    }

    if (validApps.isEmpty) {
      throw const FormatException(
        'Catalog contains no valid apps with http(s) URLs.',
      );
    }

    // Auto-create fallback category configs for any referenced categoryId
    for (final app in validApps) {
      if (seenCats.add(app.categoryId)) {
        final prettyTitle = app.categoryId
            .split(RegExp(r'[_-]+'))
            .where((w) => w.isNotEmpty)
            .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' ');
        validCategories.add(
          LibraryCategoryConfig(
            id: app.categoryId,
            title: prettyTitle.isEmpty ? 'General' : prettyTitle,
            emoji: '🌐',
            sortOrder: validCategories.length,
          ),
        );
      }
    }

    final resolvedName = rawDoc.name.isNotEmpty && rawDoc.name != 'Custom Catalog'
        ? rawDoc.name
        : (fallbackName?.trim().isNotEmpty == true
            ? fallbackName!.trim()
            : 'Custom Catalog');

    return CatalogParseResult(
      document: CatalogDocument(
        schemaVersion: rawDoc.schemaVersion,
        name: resolvedName,
        description: rawDoc.description,
        author: rawDoc.author,
        homepage: rawDoc.homepage,
        updatedAt: rawDoc.updatedAt,
        sourceFeed: sourceFeed,
        categories: validCategories,
        apps: validApps,
      ),
      warnings: warnings,
    );
  }

  static Future<CatalogFetchResult> fetchCustomFeedDetailed(
    String rawUrl, {
    required String sourceId,
  }) async {
    final normalized = normalizeFeedUrl(rawUrl);
    if (normalized == null) {
      return CatalogFetchResult(
        normalizedUrl: rawUrl.trim(),
        error: 'Enter a valid http:// or https:// JSON URL.',
      );
    }

    final candidates = buildFeedFetchCandidates(normalized);
    final originalUri = Uri.parse(normalized);
    final fallbackName = originalUri.host.replaceFirst(RegExp(r'^www\.'), '');
    String? lastError;

    for (final candidate in candidates) {
      try {
        final response = await http
            .get(Uri.parse(candidate.url), headers: candidate.headers)
            .timeout(const Duration(seconds: 8));

        if (response.statusCode != 200) {
          lastError = 'Server returned HTTP ${response.statusCode}.';
          continue;
        }

        if (response.bodyBytes.length > maxFeedBytes) {
          return CatalogFetchResult(
            normalizedUrl: normalized,
            error: 'Catalog feed is larger than 2 MB.',
          );
        }

        final parsed = parseAndValidateCatalogJson(
          utf8.decode(response.bodyBytes, allowMalformed: true),
          sourceFeed: sourceId,
          fallbackName: fallbackName,
        );

        return CatalogFetchResult(
          document: parsed.document,
          normalizedUrl: normalized,
          warnings: parsed.warnings,
        );
      } on FormatException catch (e) {
        return CatalogFetchResult(
          normalizedUrl: normalized,
          error: e.message,
        );
      } catch (e) {
        AppLogger.warn(
          'CatalogRepository',
          'Feed candidate failed: ${candidate.url}',
          e,
        );
        lastError = 'Could not download feed. Check the URL and connection.';
      }
    }

    return CatalogFetchResult(
      normalizedUrl: normalized,
      error: lastError ?? 'Could not download feed. Check the URL and connection.',
    );
  }

  static Future<CatalogDocument?> fetchCustomFeed(String url) async {
    final res = await fetchCustomFeedDetailed(url, sourceId: url.trim());
    return res.document;
  }

  static Future<void> saveCachedPayload(
    SharedPreferences prefs,
    String sourceId,
    CatalogDocument doc,
  ) async {
    await prefs.setString('$_payloadPrefix$sourceId', jsonEncode(doc.toJson()));
  }

  static CatalogDocument? loadCachedPayload(
    SharedPreferences prefs,
    String sourceId,
  ) {
    final raw = prefs.getString('$_payloadPrefix$sourceId');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return CatalogDocument.fromJson(decoded, sourceFeed: sourceId);
    } catch (_) {
      return null;
    }
  }

  static Future<void> deleteCachedPayload(
    SharedPreferences prefs,
    String sourceId,
  ) async {
    await prefs.remove('$_payloadPrefix$sourceId');
  }

  /// Generates a clean, ready-to-host Catalog JSON v2 template for users or
  /// community maintainers who want to create a separate catalog feed.
  static String buildTemplateJson() {
    final today = DateTime.now().toIso8601String().split('T').first;
    final sample = CatalogDocument(
      schemaVersion: 2,
      name: 'My Custom Web2Dock Catalog',
      description: 'Host this JSON on GitHub, Gist, or any static host and subscribe in Web2Dock.',
      author: 'YourName',
      updatedAt: today,
      categories: const [
        LibraryCategoryConfig(
          id: 'favorites',
          title: 'Favorites',
          emoji: '⭐',
          sortOrder: 0,
        ),
        LibraryCategoryConfig(
          id: 'media',
          title: 'Media & Schedules',
          emoji: '🎬',
          sortOrder: 1,
        ),
      ],
      apps: const [
        LibraryAppConfig(
          id: 'my_example_site',
          primaryUrl: 'https://example.com/',
          mirrors: ['https://www.example.org/'],
          nameOverride: 'Example Site',
          description: 'Optional one-line summary shown in the catalog card',
          scheduleUrl: 'https://example.com/schedule',
          categoryId: 'media',
          badges: ['Fast', 'Schedule'],
          priority: 10,
          isFeatured: true,
        ),
      ],
    );
    return const JsonEncoder.withIndent('  ').convert(sample.toJson());
  }

  /// Builds a one-tap deep link (`web2dock://catalog?url=...`) that opens
  /// Web2Dock directly on the Add Catalog Feed confirmation dialog.
  static String buildInstallDeepLink(String feedUrl) {
    return Uri(
      scheme: 'web2dock',
      host: 'catalog',
      queryParameters: {'url': feedUrl.trim()},
    ).toString();
  }

  /// Checks reachability of a catalog entry (primary URL + mirrors) using a
  /// lightweight streaming header probe (never downloads full HTML bodies), and
  /// returns updated [LibraryAppMetadata] with health status and working mirror URL.
  static Future<LibraryAppMetadata> probeAppHealth(
    LibraryAppConfig app,
    LibraryAppMetadata current, {
    http.Client? client,
  }) async {
    final ownsClient = client == null;
    final activeClient = client ?? http.Client();
    final candidates = [app.primaryUrl, ...app.mirrors];
    int? lastCode;

    try {
      for (final candidate in candidates) {
        try {
          final uri = Uri.parse(candidate);
          final probe = await _probeSingleUrl(activeClient, uri);
          lastCode = probe.statusCode;

          if (probe.isOnline) {
            final isRedirected =
                probe.resolvedUrl != app.primaryUrl &&
                _stripTrailingSlash(probe.resolvedUrl) !=
                    _stripTrailingSlash(app.primaryUrl);
            return current.copyWith(
              resolvedUrl: probe.resolvedUrl,
              health: isRedirected
                  ? CatalogHealthStatus.redirected
                  : CatalogHealthStatus.healthy,
              lastHttpStatus: probe.statusCode,
              lastCheckedAt: DateTime.now(),
            );
          }
        } catch (_) {
          // Try next mirror
        }
      }
    } finally {
      if (ownsClient) {
        activeClient.close();
      }
    }

    return current.copyWith(
      health: CatalogHealthStatus.unreachable,
      lastHttpStatus: lastCode,
      lastCheckedAt: DateTime.now(),
    );
  }

  static Future<({int statusCode, String resolvedUrl, bool isOnline})>
      _probeSingleUrl(http.Client client, Uri uri) async {
    const probeHeaders = {
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/134.0.0.0 Mobile Safari/537.36',
      'Accept':
          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'Accept-Language': 'en-US,en;q=0.9',
    };

    Future<({int statusCode, String resolvedUrl, Map<String, String> headers})>
        sendHeaderOnly(String method) async {
      final req = http.Request(method, uri)..headers.addAll(probeHeaders);
      final streamed =
          await client.send(req).timeout(const Duration(seconds: 7));
      // Immediately cancel body stream so multi-MB HTML responses don't time out
      try {
        await streamed.stream.listen((_) {}).cancel();
      } catch (_) {}
      return (
        statusCode: streamed.statusCode,
        resolvedUrl: streamed.request?.url.toString() ?? uri.toString(),
        headers: streamed.headers,
      );
    }

    var res = await sendHeaderOnly('HEAD');
    if (res.statusCode == 405 ||
        res.statusCode == 403 ||
        res.statusCode == 400 ||
        res.statusCode == 501) {
      res = await sendHeaderOnly('GET');
    }

    final code = res.statusCode;
    final server = (res.headers['server'] ?? '').toLowerCase();
    final hasWafHeaders =
        res.headers.containsKey('cf-ray') ||
        res.headers.containsKey('cf-mitigated') ||
        res.headers.containsKey('x-sucuri-id') ||
        res.headers.containsKey('x-vercel-id') ||
        res.headers.containsKey('x-amz-cf-id') ||
        server.contains('cloudflare') ||
        server.contains('ddos-guard') ||
        server.contains('sucuri') ||
        server.contains('akamai') ||
        server.contains('cloudfront') ||
        server.contains('bunny') ||
        server.contains('fastly');

    // 2xx/3xx = online; 403 means live TLS server rejecting non-browser client;
    // 429/503 with WAF headers means live site behind anti-bot challenge.
    final isOnline =
        (code >= 200 && code < 400) ||
        code == 403 ||
        ((code == 429 || code == 503) && hasWafHeaders);

    return (
      statusCode: code,
      resolvedUrl: res.resolvedUrl,
      isOnline: isOnline,
    );
  }

  static String _stripTrailingSlash(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;

  static LibraryAppMetadata buildInitialMetadata(LibraryAppConfig app) {
    final host = Uri.tryParse(app.primaryUrl)?.host ?? app.primaryUrl;
    final cleanHost = host.replaceFirst(RegExp(r'^www\.'), '');
    return LibraryAppMetadata(
      resolvedUrl: app.primaryUrl,
      title: app.nameOverride?.isNotEmpty == true ? app.nameOverride! : cleanHost,
      faviconUrl: app.faviconOverride?.isNotEmpty == true
          ? app.faviconOverride!
          : MetadataFetcher.googleFaviconUrl(host, size: 128),
      themeColorHex: '#6366F1',
      health: CatalogHealthStatus.unknown,
    );
  }

  static bool _isValidHttpUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }
}
