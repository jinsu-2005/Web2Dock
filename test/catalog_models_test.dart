import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:web2dock/features/website_library/domain/library_models.dart';
import 'package:web2dock/features/website_library/domain/web_app_category.dart';

void main() {
  group('Default Catalog Integrity', () {
    test('assets/catalog/default_catalog.json parses cleanly with valid entries', () {
      final file = File('assets/catalog/default_catalog.json');
      expect(file.existsSync(), isTrue);

      final raw = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final doc = CatalogDocument.fromJson(raw);

      expect(doc.categories, isNotEmpty);
      expect(doc.apps, isNotEmpty);

      final categoryIds = doc.categories.map((c) => c.id).toSet();
      expect(categoryIds.length, doc.categories.length, reason: 'Duplicate category IDs found');

      final appIds = <String>{};
      for (final app in doc.apps) {
        expect(appIds.add(app.id), isTrue, reason: 'Duplicate catalog app id: ${app.id}');
        expect(
          categoryIds.contains(app.categoryId),
          isTrue,
          reason: 'App ${app.id} references unknown categoryId ${app.categoryId}',
        );
        final uri = Uri.tryParse(app.primaryUrl);
        expect(uri, isNotNull, reason: 'Invalid primaryUrl for ${app.id}');
        expect(
          uri!.scheme == 'https' || uri.scheme == 'http',
          isTrue,
          reason: 'Non-HTTP URL for ${app.id}: ${app.primaryUrl}',
        );
        expect(uri.host, isNotEmpty, reason: 'Missing host for ${app.id}');
      }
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
}
