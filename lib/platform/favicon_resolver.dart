import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_logger.dart';

/// Smart, persistent favicon discovery service.
///
/// Many modern SPAs and smaller domains (e.g. `jjba.lol`, `weebtube.cc`,
/// `fmhy.net`, `tokyoinsider.com`) return HTTP 404 from Google's S2 favicon
/// proxy or serve HTML catch-alls at `/favicon.ico`, while exposing crisp raster
/// PNGs via `<link rel="apple-touch-icon">`, `<link rel="icon">`, or their Web
/// App Manifest. [FaviconResolver] discovers, validates (rejecting HTML/SVG),
/// and caches the best raster icon URL per host.
class FaviconResolver {
  FaviconResolver._();

  static const String _prefsKey = 'web2dock_resolved_favicons_v1';
  static const int _maxCacheEntries = 300;
  static const Duration _negativeCacheTtl = Duration(minutes: 10);
  static const Map<String, String> _browserHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/134.0.0.0 Mobile Safari/537.36',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  static SharedPreferences? _prefs;
  static final Map<String, String> _cache = <String, String>{};
  static final Map<String, DateTime> _failedAt = <String, DateTime>{};
  static final Map<String, Future<String?>> _inFlight =
      <String, Future<String?>>{};

  /// Hydrates the persistent host -> icon URL cache at startup.
  static void initialize(SharedPreferences prefs) {
    _prefs = prefs;
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _cache.clear();
        for (final entry in decoded.entries) {
          final k = entry.key.toString().trim().toLowerCase();
          final v = entry.value.toString().trim();
          if (k.isNotEmpty && _isHttpUrl(v)) {
            _cache[k] = v;
          }
        }
      }
    } catch (e) {
      AppLogger.warn('FaviconResolver', 'Failed to hydrate cache', e);
    }
  }

  /// Synchronously returns a previously resolved HD icon URL for [host].
  static String? getCached(String? host) {
    final normalized = _normalizeHost(host);
    if (normalized.isEmpty) return null;
    return _cache[normalized];
  }

  /// Clears in-memory state (useful for unit tests).
  static void clearMemoryCache() {
    _cache.clear();
    _failedAt.clear();
    _inFlight.clear();
  }

  /// Extracts the target website host from either [siteUrl] or an existing
  /// Google S2 / gstatic / DuckDuckGo / direct [faviconUrl].
  static String? extractHost(String faviconUrl, {String? siteUrl}) {
    if (siteUrl != null && siteUrl.trim().isNotEmpty) {
      final siteUri = Uri.tryParse(siteUrl.trim());
      if (siteUri != null && siteUri.host.isNotEmpty) {
        return _normalizeHost(siteUri.host);
      }
    }

    final uri = Uri.tryParse(faviconUrl.trim());
    if (uri == null || uri.host.isEmpty) return null;
    final hostLower = uri.host.toLowerCase();

    // Google S2: https://www.google.com/s2/favicons?domain=jjba.lol&sz=128
    if (hostLower == 'www.google.com' || hostLower == 'google.com') {
      final domain = uri.queryParameters['domain']?.trim();
      if (domain != null && domain.isNotEmpty) {
        final parsed = domain.contains('://') ? Uri.tryParse(domain)?.host : domain;
        if (parsed != null && parsed.isNotEmpty) {
          return _normalizeHost(parsed);
        }
      }
    }

    // Google gstatic faviconV2: ...?url=https://jjba.lol&size=128
    if (hostLower.endsWith('gstatic.com')) {
      final rawTarget = uri.queryParameters['url']?.trim();
      if (rawTarget != null && rawTarget.isNotEmpty) {
        final targetHost = Uri.tryParse(rawTarget)?.host ?? rawTarget;
        if (targetHost.isNotEmpty) return _normalizeHost(targetHost);
      }
    }

    // DuckDuckGo: https://icons.duckduckgo.com/ip3/jjba.lol.ico
    if (hostLower == 'icons.duckduckgo.com' && uri.pathSegments.length >= 2) {
      final seg = uri.pathSegments.last.replaceFirst(RegExp(r'\.ico$'), '');
      if (seg.isNotEmpty) return _normalizeHost(seg);
    }

    return _normalizeHost(uri.host);
  }

  /// Resolves and caches a verified raster icon URL for [rawHost].
  static Future<String?> resolveForHost(
    String rawHost, {
    String? pageUrl,
    http.Client? client,
  }) {
    final host = _normalizeHost(rawHost);
    if (host.isEmpty) return Future.value(null);

    final existing = _cache[host];
    if (existing != null) return Future.value(existing);

    final lastFail = _failedAt[host];
    if (lastFail != null &&
        DateTime.now().difference(lastFail) < _negativeCacheTtl) {
      return Future.value(null);
    }

    return _inFlight.putIfAbsent(host, () async {
      final ownsClient = client == null;
      final activeClient = client ?? http.Client();
      try {
        final resolved = await _discoverIcon(
          activeClient,
          host,
          pageUrl: pageUrl,
        );
        if (resolved != null && resolved.isNotEmpty) {
          _cache[host] = resolved;
          _failedAt.remove(host);
          await _persistCache();
          return resolved;
        }
        _failedAt[host] = DateTime.now();
        return null;
      } catch (e) {
        AppLogger.warn('FaviconResolver', 'Resolution failed for $host', e);
        _failedAt[host] = DateTime.now();
        return null;
      } finally {
        _inFlight.remove(host);
        if (ownsClient) activeClient.close();
      }
    });
  }

  /// Parses `<link>` tags from [html] and returns raster icon URLs sorted from
  /// highest quality (`apple-touch-icon`, largest PNG) to lowest. Skips CSS,
  /// preload assets, data URIs, and raw `.svg` files.
  static List<String> extractIconCandidatesFromHtml(
    String html,
    Uri baseUri,
  ) {
    final scored = <({int score, String url})>[];
    final seen = <String>{};
    final linkTags =
        RegExp(r'<link\b[^>]+>', caseSensitive: false).allMatches(html);

    for (final match in linkTags) {
      final tag = match.group(0) ?? '';
      final relRaw = _extractAttr(tag, 'rel')?.toLowerCase() ?? '';
      final href = _extractAttr(tag, 'href')?.trim() ?? '';
      if (relRaw.isEmpty || href.isEmpty || href.startsWith('data:')) continue;

      final tokens = relRaw
          .split(RegExp(r'\s+'))
          .where((t) => t.isNotEmpty)
          .toSet();

      if (tokens.contains('stylesheet') ||
          tokens.contains('preload') ||
          tokens.contains('modulepreload') ||
          tokens.contains('manifest') ||
          tokens.contains('canonical')) {
        continue;
      }

      final isAppleTouch = tokens.contains('apple-touch-icon') ||
          tokens.contains('apple-touch-icon-precomposed');
      final isIcon = tokens.contains('icon');
      if (!isAppleTouch && !isIcon) continue;

      final type = (_extractAttr(tag, 'type') ?? '').toLowerCase();
      final resolved = _resolveRelative(href, baseUri);
      if (!_isHttpUrl(resolved)) continue;

      final lowerPath = (Uri.tryParse(resolved)?.path ?? '').toLowerCase();
      if (type.contains('svg') || lowerPath.endsWith('.svg')) {
        // Flutter's Image widget decodes raster formats only (PNG/WebP/ICO/JPG)
        continue;
      }

      if (!seen.add(resolved)) continue;

      final sizeScore = _parseMaxSize(_extractAttr(tag, 'sizes'));
      var baseScore = isAppleTouch ? 1000 : 400;
      if (type.contains('png') || lowerPath.endsWith('.png')) {
        baseScore += 200;
      } else if (type.contains('webp') || lowerPath.endsWith('.webp')) {
        baseScore += 180;
      } else if (lowerPath.endsWith('.ico')) {
        baseScore += 50;
      }

      scored.add((score: baseScore + sizeScore, url: resolved));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.map((e) => e.url).toList();
  }

  /// Extracts `<link rel="manifest" href="...">` URL from [html] if present.
  static String? extractManifestUrlFromHtml(String html, Uri baseUri) {
    final linkTags =
        RegExp(r'<link\b[^>]+>', caseSensitive: false).allMatches(html);
    for (final match in linkTags) {
      final tag = match.group(0) ?? '';
      final relRaw = _extractAttr(tag, 'rel')?.toLowerCase() ?? '';
      final tokens = relRaw.split(RegExp(r'\s+')).toSet();
      if (!tokens.contains('manifest')) continue;
      final href = _extractAttr(tag, 'href')?.trim() ?? '';
      if (href.isEmpty) continue;
      final resolved = _resolveRelative(href, baseUri);
      if (_isHttpUrl(resolved)) return resolved;
    }
    return null;
  }

  /// Parses raster icon URLs from a Web App Manifest JSON string, sorted largest
  /// first (skipping `.svg`).
  static List<String> extractIconCandidatesFromManifest(
    String manifestJson,
    Uri manifestUri,
  ) {
    try {
      final decoded = jsonDecode(manifestJson);
      if (decoded is! Map) return const [];
      final icons = decoded['icons'];
      if (icons is! List) return const [];

      final scored = <({int score, String url})>[];
      final seen = <String>{};
      for (final item in icons) {
        if (item is! Map) continue;
        final src = item['src']?.toString().trim() ?? '';
        final type = item['type']?.toString().toLowerCase() ?? '';
        if (src.isEmpty || src.startsWith('data:') || type.contains('svg')) {
          continue;
        }
        final resolved = _resolveRelative(src, manifestUri);
        final pathLower = (Uri.tryParse(resolved)?.path ?? '').toLowerCase();
        if (!_isHttpUrl(resolved) || pathLower.endsWith('.svg')) continue;
        if (!seen.add(resolved)) continue;

        final size = _parseMaxSize(item['sizes']?.toString());
        // Prefer crisp 128-512px icons without pulling huge 2048px splash images
        final score = (size >= 64 && size <= 512) ? 1000 + size : size;
        scored.add((score: score, url: resolved));
      }

      scored.sort((a, b) => b.score.compareTo(a.score));
      return scored.map((e) => e.url).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<String?> _discoverIcon(
    http.Client client,
    String host, {
    String? pageUrl,
  }) async {
    final candidates = <String>[];
    final seen = <String>{};
    void addCandidate(String url) {
      if (_isHttpUrl(url) && seen.add(url)) {
        candidates.add(url);
      }
    }

    // 1. Fetch homepage HTML (bounded to 96 KB) to read real <link> & manifest icons
    final startUri = Uri.tryParse(pageUrl ?? 'https://$host/') ??
        Uri.parse('https://$host/');
    Uri effectiveBase = startUri;
    try {
      final page = await _fetchBoundedText(client, startUri, maxBytes: 96 * 1024);
      if (page != null) {
        effectiveBase = page.finalUri;
        for (final url in extractIconCandidatesFromHtml(page.text, effectiveBase)) {
          addCandidate(url);
        }

        // Parse web manifest if available and few/no <link> candidates found
        final manifestUrl =
            extractManifestUrlFromHtml(page.text, effectiveBase);
        if (manifestUrl != null && candidates.length < 3) {
          final manifestRes = await _fetchBoundedText(
            client,
            Uri.parse(manifestUrl),
            maxBytes: 32 * 1024,
          );
          if (manifestRes != null) {
            for (final url in extractIconCandidatesFromManifest(
              manifestRes.text,
              manifestRes.finalUri,
            )) {
              addCandidate(url);
            }
          }
        }
      }
    } catch (_) {
      // Proceed to direct well-known icon probes
    }

    // 2. Direct well-known root raster paths on the site origin
    final origin = '${effectiveBase.scheme}://${effectiveBase.host}';
    for (final path in const [
      '/apple-touch-icon.png',
      '/apple-touch-icon-precomposed.png',
      '/favicon-192x192.png',
      '/favicon.png',
      '/favicon.ico',
    ]) {
      addCandidate('$origin$path');
    }

    // 3. Third-party favicon fallbacks
    addCandidate('https://icons.duckduckgo.com/ip3/$host.ico');
    addCandidate(
      'https://t2.gstatic.com/faviconV2?client=SOCIAL&type=FAVICON'
      '&fallback_opts=TYPE,SIZE,URL&url=https://$host&size=128',
    );

    // Probe candidates in priority order and pick the first genuine raster image
    for (final url in candidates.take(8)) {
      if (await _verifyRasterImageUrl(client, url)) {
        return url;
      }
    }

    return null;
  }

  static Future<({String text, Uri finalUri})?> _fetchBoundedText(
    http.Client client,
    Uri uri, {
    required int maxBytes,
  }) async {
    final req = http.Request('GET', uri)..headers.addAll(_browserHeaders);
    final streamed = await client.send(req).timeout(const Duration(seconds: 6));
    if (streamed.statusCode < 200 || streamed.statusCode >= 400) {
      await streamed.stream.listen((_) {}).cancel();
      return null;
    }

    final bytes = <int>[];
    final completer = Completer<void>();
    late StreamSubscription<List<int>> sub;
    sub = streamed.stream.listen(
      (chunk) {
        final remaining = maxBytes - bytes.length;
        if (remaining > 0) {
          bytes.addAll(
            chunk.length <= remaining ? chunk : chunk.sublist(0, remaining),
          );
        }
        if (bytes.length >= maxBytes && !completer.isCompleted) {
          sub.cancel();
          completer.complete();
        }
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete();
      },
      onError: (_) {
        if (!completer.isCompleted) completer.complete();
      },
      cancelOnError: true,
    );

    await completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => sub.cancel(),
    );
    return (
      text: utf8.decode(bytes, allowMalformed: true),
      finalUri: streamed.request?.url ?? uri,
    );
  }

  /// Verifies [url] returns HTTP 200 with a genuine raster image Content-Type
  /// (rejecting HTML catch-alls and raw SVGs).
  static Future<bool> _verifyRasterImageUrl(
    http.Client client,
    String url,
  ) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;

    Future<bool?> check(String method) async {
      final req = http.Request(method, uri)
        ..headers.addAll({
          ..._browserHeaders,
          'Accept': 'image/avif,image/webp,image/png,image/x-icon,image/*,*/*;q=0.5',
        });
      final streamed =
          await client.send(req).timeout(const Duration(seconds: 5));
      try {
        await streamed.stream.listen((_) {}).cancel();
      } catch (_) {}

      if (streamed.statusCode == 405 || streamed.statusCode == 501) {
        return null; // retry with GET
      }
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        return false;
      }

      final ct = (streamed.headers['content-type'] ?? '').toLowerCase();
      final len = int.tryParse(streamed.headers['content-length'] ?? '');
      if (len != null && len < 64) return false;
      if (ct.contains('text/html') ||
          ct.contains('application/xhtml') ||
          ct.contains('svg')) {
        return false;
      }
      if (ct.startsWith('image/')) return true;
      // Some CDNs serve PNG/ICO as application/octet-stream
      if (ct.contains('octet-stream')) {
        final p = uri.path.toLowerCase();
        return p.endsWith('.png') ||
            p.endsWith('.ico') ||
            p.endsWith('.webp') ||
            p.endsWith('.jpg') ||
            p.endsWith('.jpeg');
      }
      return false;
    }

    try {
      final headResult = await check('HEAD');
      if (headResult != null) return headResult;
      return (await check('GET')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _persistCache() async {
    final prefs = _prefs;
    if (prefs == null) return;
    while (_cache.length > _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    try {
      await prefs.setString(_prefsKey, jsonEncode(_cache));
    } catch (_) {}
  }

  static String? _extractAttr(String tag, String attr) {
    final doubleQuoted = RegExp(
      '\\b$attr\\s*=\\s*"([^"]*)"',
      caseSensitive: false,
    ).firstMatch(tag);
    if (doubleQuoted != null) return doubleQuoted.group(1);
    final singleQuoted = RegExp(
      "\\b$attr\\s*=\\s*'([^']*)'",
      caseSensitive: false,
    ).firstMatch(tag);
    if (singleQuoted != null) return singleQuoted.group(1);
    final unquoted = RegExp(
      '\\b$attr\\s*=\\s*([^\\s>]+)',
      caseSensitive: false,
    ).firstMatch(tag);
    return unquoted?.group(1);
  }

  static int _parseMaxSize(String? rawSizes) {
    if (rawSizes == null || rawSizes.isEmpty) return 0;
    var best = 0;
    for (final m in RegExp(r'(\d+)x(\d+)', caseSensitive: false)
        .allMatches(rawSizes)) {
      final w = int.tryParse(m.group(1) ?? '') ?? 0;
      if (w > best) best = w;
    }
    return best;
  }

  static String _resolveRelative(String href, Uri baseUri) {
    try {
      return baseUri.resolve(href).toString();
    } catch (_) {
      return href;
    }
  }

  static String _normalizeHost(String? raw) {
    if (raw == null) return '';
    return raw.trim().toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  }

  static bool _isHttpUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }
}
