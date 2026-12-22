import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web2dock/features/settings/domain/app_settings.dart';
import 'package:web2dock/features/settings/presentation/app_settings_provider.dart';
import 'package:web2dock/features/settings/presentation/permissions_provider.dart';

void main() {
  group('AppSettings & AppSettingsNotifier', () {
    test('clamps text zoom and auto refresh interval on decode', () {
      final decoded = AppSettings.fromJson({
        'themeMode': 'light',
        'defaultTextZoom': 999,
        'autoRefreshInterval': 1,
        'notchTransparency': 0.0,
      });

      expect(decoded.themeMode, ThemeMode.light);
      expect(decoded.defaultTextZoom, 160);
      expect(decoded.autoRefreshInterval, 5);
      expect(decoded.notchTransparency, 0.15);
    });

    test('migrates legacy webnest_app_settings key to web2dock_app_settings', () async {
      SharedPreferences.setMockInitialValues({
        'webnest_app_settings': jsonEncode({
          'httpsOnlyEnabled': false,
          'defaultMode': 'desktop',
        }),
      });
      final prefs = await SharedPreferences.getInstance();
      final notifier = AppSettingsNotifier(prefs);

      expect(notifier.state.httpsOnlyEnabled, isFalse);
      expect(notifier.state.defaultMode, AppDefaultMode.desktop);
      expect(prefs.containsKey('web2dock_app_settings'), isTrue);
    });

    test('manages whitelisted hosts and custom catalog URLs without duplicates', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final notifier = AppSettingsNotifier(prefs);

      await notifier.addWhitelistedHost('Example.ORG');
      await notifier.addWhitelistedHost('example.org');
      expect(notifier.state.whitelistedHosts, ['example.org']);

      await notifier.removeWhitelistedHost('example.org');
      expect(notifier.state.whitelistedHosts, isEmpty);

      await notifier.addCustomCatalogUrl('https://example.org/feed.json');
      await notifier.addCustomCatalogUrl('https://example.org/feed.json');
      expect(notifier.state.customCatalogUrls, ['https://example.org/feed.json']);

      await notifier.removeCustomCatalogUrl('https://example.org/feed.json');
      expect(notifier.state.customCatalogUrls, isEmpty);
    });
  });

  group('AppPermissions & PermissionsNotifier', () {
    test('migrates legacy webfusex_permissions and strips removed phantom resources', () async {
      SharedPreferences.setMockInitialValues({
        'webfusex_permissions': jsonEncode({
          'defaultPermissions': {
            'Camera': 'granted',
            'MIDI': 'granted', // legacy phantom permission — should be ignored
          },
          'sitePermissions': {
            'https://meet.example': {
              'Microphone': 'granted',
              'Notifications': 'denied', // phantom — should be stripped
            },
          },
        }),
      });
      final prefs = await SharedPreferences.getInstance();
      final notifier = PermissionsNotifier(prefs);

      expect(
        notifier.getPermission('https://other.example', WebPermissionResources.camera),
        PermissionState.granted,
      );
      expect(
        notifier.getPermission('https://meet.example', WebPermissionResources.microphone),
        PermissionState.granted,
      );
      expect(
        notifier.state.sitePermissions['https://meet.example']?.containsKey('Notifications'),
        isFalse,
      );
      expect(prefs.containsKey('web2dock_permissions'), isTrue);
    });

    test('per-site permission overrides default and clears cleanly by host', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final notifier = PermissionsNotifier(prefs);

      await notifier.setDefaultPermission(WebPermissionResources.location, PermissionState.denied);
      await notifier.setSitePermission(
        'https://maps.example.com',
        WebPermissionResources.location,
        PermissionState.granted,
      );

      expect(
        notifier.getPermission('https://maps.example.com', WebPermissionResources.location),
        PermissionState.granted,
      );
      expect(
        notifier.getPermission('https://other.example.com', WebPermissionResources.location),
        PermissionState.denied,
      );

      await notifier.clearPermissionsForHost('maps.example.com');
      expect(
        notifier.getPermission('https://maps.example.com', WebPermissionResources.location),
        PermissionState.denied,
      );
    });
  });
}
