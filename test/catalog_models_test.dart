import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:web2dock/features/website_library/data/catalog_repository.dart';
import 'package:web2dock/features/website_library/domain/library_models.dart';
import 'package:web2dock/features/website_library/domain/web_app_category.dart';

void main() {
  group('Default Catalog Integrity', () {
    test('assets/catalog/default_catalog.json parses cleanly as an empty BYO catalog', () {
      final file = File('assets/catalog/default_catalog.json');
      expect(file.existsSync(), isTrue);

      final raw = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final doc = CatalogDocument.fromJson(raw, sourceFeed: 'built-in');

      expect(doc.schemaVersion, 2);
      expect(doc.categories, isEmpty);
      expect(doc.apps, isEmpty);
    });

    test('docs/catalog_template.json parses cleanly as valid v2 template', () {
      final file = File('docs/catalog_template.json');
      expect(file.existsSync(), isTrue);

      final parsed = CatalogRepository.parseAndValidateCatalogJson(
        file.readAsStringSync(),
        sourceFeed: 'template',
      );
      expect(parsed.document.schemaVersion, 2);
      expect(parsed.document.apps, isNotEmpty);
      expect(parsed.document.apps.first.scheduleUrl, isNotNull);
      expect(parsed.document.apps.first.description, isNotEmpty);
    });

    test('WebAppCategory sanitizes legacy mojibake emojis', () {
      final cat = WebAppCategory.fromJson(const {
        'id': 'legacy',
        'name': 'Movies',
        'emoji': 'dYZO',
        'sortOrder': 1,
      });
      expect(cat.emoji, '📁');
    });
  });

  group('External Catalog Feed Utilities', () {
    test('normalizes GitHub blob and Gist URLs to raw endpoints', () {
      expect(
        CatalogRepository.normalizeFeedUrl(
          'https://github.com/alice/my-catalog/blob/main/catalog.json',
        ),
        'https://raw.githubusercontent.com/alice/my-catalog/main/catalog.json',
      );
      expect(
        CatalogRepository.normalizeFeedUrl(
          'https://github.com/alice/my-catalog/tree/main',
        ),
        'https://raw.githubusercontent.com/alice/my-catalog/main/catalog.json',
      );
      expect(
        CatalogRepository.normalizeFeedUrl(
          'https://github.com/alice/my-catalog',
        ),
        'https://raw.githubusercontent.com/alice/my-catalog/main/catalog.json',
      );
      final candidates = CatalogRepository.buildFeedFetchCandidates(
        'https://raw.githubusercontent.com/alice/my-catalog/main/catalog.json',
      );
      expect(candidates.length, 3);
      expect(
        candidates[0].url,
        'https://api.github.com/repos/alice/my-catalog/contents/catalog.json?ref=main',
      );
      expect(
        candidates[1].url,
        'https://cdn.jsdelivr.net/gh/alice/my-catalog@main/catalog.json',
      );
      expect(
        candidates[2].url,
        'https://raw.githubusercontent.com/alice/my-catalog/main/catalog.json',
      );
      expect(
        CatalogRepository.normalizeFeedUrl(
          'https://gist.github.com/alice/1234567890abcdef',
        ),
        'https://gist.githubusercontent.com/alice/1234567890abcdef/raw',
      );
      expect(
        CatalogRepository.normalizeFeedUrl('example.com/catalog.json'),
        'https://example.com/catalog.json',
      );
      expect(
        CatalogRepository.normalizeFeedUrl('javascript:alert(1)'),
        isNull,
      );
    });

    test('validates JSON schema, strips unsafe URLs, and auto-creates missing categories', () {
      final raw = jsonEncode({
        'schemaVersion': 2,
        'name': 'Community Pack',
        'author': 'dev',
        'categories': [],
        'apps': [
          {
            'id': 'good_site',
            'primaryUrl': 'https://example.com/',
            'mirrors': ['https://backup.example.com/', 'javascript:evil()'],
            'scheduleUrl': 'https://example.com/schedule',
            'description': 'Daily updates',
            'categoryId': 'my_custom_cat',
            'badges': ['Fast'],
            'priority': 10,
          },
          {
            'id': 'good_site', // duplicate id — should be skipped
            'primaryUrl': 'https://duplicate.example.com/',
            'categoryId': 'my_custom_cat',
          },
          {
            'id': 'bad_scheme',
            'primaryUrl': 'file:///etc/passwd',
            'categoryId': 'my_custom_cat',
          },
        ],
      });

      final result = CatalogRepository.parseAndValidateCatalogJson(
        raw,
        sourceFeed: 'ext_1',
      );

      expect(result.document.name, 'Community Pack');
      expect(result.document.author, 'dev');
      expect(result.document.apps.length, 1);
      final app = result.document.apps.first;
      expect(app.id, 'good_site');
      expect(app.mirrors, ['https://backup.example.com/']);
      expect(app.scheduleUrl, 'https://example.com/schedule');
      expect(app.description, 'Daily updates');
      expect(result.document.categories.map((c) => c.id), ['my_custom_cat']);
      expect(result.document.categories.first.title, 'My Custom Cat');
      expect(result.warnings.length, 2);
    });

    test('builds valid v2 template JSON and deep-link URI', () {
      final templateJson = CatalogRepository.buildTemplateJson();
      final parsed = CatalogRepository.parseAndValidateCatalogJson(
        templateJson,
        sourceFeed: 'local_test',
      );
      expect(parsed.document.apps, isNotEmpty);

      final link = CatalogRepository.buildInstallDeepLink(
        'https://raw.githubusercontent.com/user/repo/main/catalog.json',
      );
      final uri = Uri.parse(link);
      expect(uri.scheme, 'web2dock');
      expect(uri.host, 'catalog');
      expect(
        uri.queryParameters['url'],
        'https://raw.githubusercontent.com/user/repo/main/catalog.json',
      );
    });
  });
}
