import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/app_logger.dart';
import '../features/website_app/domain/web_app.dart';

/// Fetches website metadata (title, theme color, favicon, manifest name)
/// to pre-fill the Add Website flow.
class MetadataFetcher {
  static const Duration _timeout = Duration(seconds: 10);

  static Future<WebsiteMetadata> fetch(String rawUrl) async {
    final normalized = normalizeUrl(rawUrl);
    final parsed = Uri.tryParse(normalized);
    if (parsed == null || parsed.host.isEmpty) {
      throw const FormatException('Invalid website URL');
    }

    try {
      final response = await http
          .get(
            parsed,
            headers: const {
              'User-Agent':
                  'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 '
                  '(KHTML, like Gecko) Chrome/134.0.0.0 Mobile Safari/537.36',
              'Accept': 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.8',
            },
          )
          .timeout(_timeout);

      final finalUrl = response.request?.url.toString() ?? normalized;
      if (response.statusCode < 200 || response.statusCode >= 400) {
        return _fallback(finalUrl);
      }

      final html = response.body;
      final baseUri = Uri.parse(finalUrl);

      final title = _unescapeHtml(_extractTitle(html));
      final themeColor = _extractThemeColor(html);
      final faviconUrl = _extractFavicon(html, baseUri);
      final manifestName = await _extractManifestName(html, baseUri);

      return WebsiteMetadata(
        resolvedUrl: finalUrl,
        title: manifestName.isNotEmpty
            ? manifestName
            : (title.isNotEmpty ? title : hostLabel(finalUrl)),
        faviconUrl: faviconUrl,
        themeColorHex: themeColor.isNotEmpty ? themeColor : '#6366F1',
        manifestName: manifestName,
      );
    } catch (e) {
      AppLogger.warn('MetadataFetcher', 'Falling back for $normalized', e);
      return _fallback(normalized);
    }
  }

  static String normalizeUrl(String raw) {
    var url = raw.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    return url;
  }

  static String hostLabel(String url) {
    final host = Uri.tryParse(url)?.host ?? url;
    return host.replaceFirst(RegExp(r'^www\.'), '');
  }

  static String googleFaviconUrl(String host, {int size = 128}) {
    return 'https://www.google.com/s2/favicons?domain=$host&sz=$size';
  }

  static WebsiteMetadata _fallback(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return WebsiteMetadata(
      resolvedUrl: url,
      title: hostLabel(url),
      faviconUrl: googleFaviconUrl(host),
      themeColorHex: '#6366F1',
      manifestName: '',
    );
  }

  static String _extractTitle(String html) {
    final match = RegExp(
      r'<title[^>]*>([\s\S]*?)</title>',
      caseSensitive: false,
    ).firstMatch(html);
    return match?.group(1)?.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
  }

  static String _extractThemeColor(String html) {
    final metaTags = RegExp(r'<meta\b[^>]+>', caseSensitive: false).allMatches(html);
    for (final tagMatch in metaTags) {
      final tag = tagMatch.group(0) ?? '';
      if (RegExp(r'''name=["']theme-color["']''', caseSensitive: false).hasMatch(tag)) {
        final content = RegExp(
          r'''content=["']([^"']+)["']''',
          caseSensitive: false,
        ).firstMatch(tag)?.group(1)?.trim();
        if (content != null && content.startsWith('#')) {
          return content;
        }
      }
    }
    return '';
  }

  static String _extractFavicon(String html, Uri baseUri) {
    final linkTags = RegExp(r'<link\b[^>]+>', caseSensitive: false).allMatches(html);
    final candidates = <int, String>{};

    for (final tagMatch in linkTags) {
      final tag = tagMatch.group(0) ?? '';
      final rel = RegExp(r'''rel=["']([^"']+)["']''', caseSensitive: false)
          .firstMatch(tag)
          ?.group(1)
          ?.toLowerCase();
      final href = RegExp(r'''href=["']([^"']+)["']''', caseSensitive: false)
          .firstMatch(tag)
          ?.group(1)
          ?.trim();
      if (rel == null || href == null || href.isEmpty) continue;

      if (rel.contains('apple-touch-icon')) {
        candidates.putIfAbsent(0, () => _resolveUrl(href, baseUri));
      } else if (rel == 'icon' || rel == 'shortcut icon') {
        candidates.putIfAbsent(1, () => _resolveUrl(href, baseUri));
      }
    }

    if (candidates.containsKey(0)) return candidates[0]!;
    if (candidates.containsKey(1)) return candidates[1]!;
    return googleFaviconUrl(baseUri.host);
  }

  static Future<String> _extractManifestName(String html, Uri baseUri) async {
    final linkTags = RegExp(r'<link\b[^>]+>', caseSensitive: false).allMatches(html);
    String? manifestHref;
    for (final tagMatch in linkTags) {
      final tag = tagMatch.group(0) ?? '';
      if (RegExp(r'''rel=["']manifest["']''', caseSensitive: false).hasMatch(tag)) {
        manifestHref = RegExp(r'''href=["']([^"']+)["']''', caseSensitive: false)
            .firstMatch(tag)
            ?.group(1)
            ?.trim();
        break;
      }
    }
    if (manifestHref == null || manifestHref.isEmpty) return '';

    try {
      final manifestUrl = _resolveUrl(manifestHref, baseUri);
      final response = await http
          .get(Uri.parse(manifestUrl))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is Map<String, dynamic>) {
          return (decoded['short_name'] ?? decoded['name'] ?? '').toString().trim();
        }
      }
    } catch (_) {}

    return '';
  }

  static String _resolveUrl(String href, Uri baseUri) {
    try {
      return baseUri.resolve(href).toString();
    } catch (_) {
      return href;
    }
  }

  static String _unescapeHtml(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ');
  }
}
