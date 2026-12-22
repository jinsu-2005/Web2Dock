import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../../core/app_logger.dart';
import '../../../platform/metadata_fetcher.dart';
import '../domain/library_models.dart';

/// Loads Web2Dock's built-in curated JSON catalog plus any user-added custom JSON
/// catalog feeds, and runs throttled health validation with automatic mirror failover.
class CatalogRepository {
  static const String _builtInAssetPath = 'assets/catalog/default_catalog.json';

  static Future<CatalogDocument> loadBuiltInCatalog() async {
    try {
      final raw = await rootBundle.loadString(_builtInAssetPath);
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return CatalogDocument.fromJson(decoded, sourceFeed: 'built-in');
    } catch (e, st) {
      AppLogger.error('CatalogRepository', 'Failed to load built-in catalog', e, st);
      return const CatalogDocument(categories: [], apps: []);
    }
  }

  static Future<CatalogDocument?> fetchCustomFeed(String url) async {
    try {
      final uri = Uri.tryParse(url.trim());
      if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
        return null;
      }
      final response = await http
          .get(uri, headers: const {'User-Agent': 'Web2Dock/2.0 CatalogFetcher'})
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      return CatalogDocument.fromJson(decoded, sourceFeed: url.trim());
    } catch (e) {
      AppLogger.warn('CatalogRepository', 'Failed custom catalog feed: $url', e);
      return null;
    }
  }

  /// Checks reachability of a catalog entry (primary URL + mirrors) and returns
  /// updated [LibraryAppMetadata] with health status and working mirror URL if primary failed.
  static Future<LibraryAppMetadata> probeAppHealth(
    LibraryAppConfig app,
    LibraryAppMetadata current,
  ) async {
    final candidates = [app.primaryUrl, ...app.mirrors];
    int? lastCode;

    for (final candidate in candidates) {
      try {
        final uri = Uri.parse(candidate);
        final response = await http
            .head(
              uri,
              headers: const {
                'User-Agent':
                    'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 '
                    '(KHTML, like Gecko) Chrome/134.0.0.0 Mobile Safari/537.36',
              },
            )
            .timeout(const Duration(seconds: 6));

        var statusCode = response.statusCode;
        var resolvedUrl = response.request?.url.toString() ?? candidate;

        // Some hosts reject HEAD (405) — fall back to lightweight GET
        if (statusCode == 405 || statusCode == 403) {
          final getResp = await http
              .get(
                uri,
                headers: const {
                  'User-Agent':
                      'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 '
                      '(KHTML, like Gecko) Chrome/134.0.0.0 Mobile Safari/537.36',
                },
              )
              .timeout(const Duration(seconds: 6));
          statusCode = getResp.statusCode;
          resolvedUrl = getResp.request?.url.toString() ?? candidate;
        }

        lastCode = statusCode;
        if (statusCode >= 200 && statusCode < 400) {
          final isRedirected = resolvedUrl != app.primaryUrl;
          return current.copyWith(
            resolvedUrl: resolvedUrl,
            health: isRedirected
                ? CatalogHealthStatus.redirected
                : CatalogHealthStatus.healthy,
            lastHttpStatus: statusCode,
            lastCheckedAt: DateTime.now(),
          );
        }
      } catch (_) {
        // Try next mirror
      }
    }

    return current.copyWith(
      health: CatalogHealthStatus.unreachable,
      lastHttpStatus: lastCode,
      lastCheckedAt: DateTime.now(),
    );
  }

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
}
