import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web2dock/features/backup/data/backup_service.dart';
import 'package:web2dock/features/settings/domain/app_settings.dart';
import 'package:web2dock/features/settings/presentation/permissions_provider.dart';
import 'package:web2dock/features/website_app/domain/web_app.dart';
import 'package:web2dock/features/website_library/domain/web_app_category.dart';
import 'package:web2dock/features/website_library/domain/web_app_folder.dart';

void main() {
  group('BackupService', () {
    test('round-trips full BackupPayload cleanly', () {
      final now = DateTime.utc(2026, 10, 15, 12, 30);
      final original = BackupPayload(
        apps: [
          WebApp(
            id: 'wiki',
            url: 'https://en.wikipedia.org/',
            name: 'Wikipedia',
            customDisplayName: 'Wiki',
            customShortName: 'WP',
            category: 'general',
            folderId: 'f1',
            isFavorite: true,
            isBiometricLocked: true,
            lastUsed: now,
            whitelistedHosts: const ['upload.wikimedia.org'],
            httpsOnlyOverride: false,
            textZoomOverride: 120,
          ),
        ],
        folders: const [
          WebAppFolder(id: 'f1', name: 'Reference', sortOrder: 0),
        ],
        categories: const [
          WebAppCategory(id: 'general', name: 'General', emoji: '🌐', sortOrder: 0),
        ],
        settings: const AppSettings(
          themeMode: ThemeMode.light,
          httpsOnlyEnabled: true,
          defaultTextZoom: 110,
          whitelistedHosts: ['example.org'],
          customCatalogUrls: ['https://example.org/catalog.json'],
        ),
        permissions: const AppPermissions(
          defaultPermissions: {
            WebPermissionResources.camera: PermissionState.denied,
            WebPermissionResources.microphone: PermissionState.prompt,
            WebPermissionResources.location: PermissionState.prompt,
            WebPermissionResources.protectedMedia: PermissionState.granted,
          },
          sitePermissions: {
            'https://en.wikipedia.org': {
              WebPermissionResources.camera: PermissionState.granted,
            },
          },
        ),
      );

      final encoded = BackupService.encodeBackup(original);
      final restored = BackupService.decodeBackup(encoded);

      expect(restored.apps.length, 1);
      expect(restored.apps.first, original.apps.first);
      expect(restored.folders.length, 1);
      expect(restored.folders.first.name, 'Reference');
      expect(restored.categories.length, 1);
      expect(restored.settings.themeMode, ThemeMode.light);
      expect(restored.settings.defaultTextZoom, 110);
      expect(restored.settings.whitelistedHosts, ['example.org']);
      expect(restored.settings.customCatalogUrls, ['https://example.org/catalog.json']);
      expect(
        restored.permissions.defaultPermissions[WebPermissionResources.camera],
        PermissionState.denied,
      );
      expect(
        restored.permissions.sitePermissions['https://en.wikipedia.org']?[WebPermissionResources.camera],
        PermissionState.granted,
      );
    });

    test('rejects invalid JSON or missing apps array', () {
      expect(() => BackupService.decodeBackup('[]'), throwsFormatException);
      expect(() => BackupService.decodeBackup('{}'), throwsFormatException);
      expect(() => BackupService.decodeBackup('{"apps": "bad"}'), throwsFormatException);
    });

    test('filters out malformed app entries missing id or url', () {
      final restored = BackupService.decodeBackup('''
        {
          "apps": [
            {"id": "", "url": "https://a.com", "name": "No ID"},
            {"id": "ok1", "url": "", "name": "No URL"},
            {"id": "ok2", "url": "https://valid.example/", "name": "Valid"}
          ]
        }
      ''');

      expect(restored.apps.length, 1);
      expect(restored.apps.first.id, 'ok2');
    });
  });
}
