import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web2dock/features/website_app/domain/web_app.dart';
import 'package:web2dock/features/website_app/presentation/web_app_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Mock native channels invoked on removeApp
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('io.github.jinsu2005.web2dock/storage'),
      (_) async => true,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('io.github.jinsu2005.web2dock/shortcut'),
      (_) async => 'SUCCESS',
    );
  });

  group('WebApp model & WebAppNotifier', () {
    test('WebApp.copyWith can explicitly clear nullable overrides back to null', () {
      const app = WebApp(
        id: 'app1',
        url: 'https://example.org',
        name: 'Example',
        jsEnabledOverride: false,
        textZoomOverride: 130,
        httpsOnlyOverride: false,
      );

      final cleared = app.copyWith(
        jsEnabledOverride: null,
        textZoomOverride: null,
        httpsOnlyOverride: null,
      );

      expect(cleared.jsEnabledOverride, isNull);
      expect(cleared.textZoomOverride, isNull);
      expect(cleared.httpsOnlyOverride, isNull);
      expect(cleared.name, 'Example');
    });

    test('migrates legacy streamnest_web_apps key and category display names to IDs', () async {
      SharedPreferences.setMockInitialValues({
        'streamnest_web_apps': jsonEncode([
          {
            'id': 'legacy_1',
            'url': 'https://mangadex.org/',
            'name': 'MangaDex',
            'category': 'Manga', // legacy display name instead of 'manga' ID
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final notifier = WebAppNotifier(prefs);

      expect(notifier.state.apps.length, 1);
      expect(notifier.state.apps.first.category, 'manga');
      expect(prefs.containsKey('web2dock_web_apps'), isTrue);
    });

    test('supports folders, category rename migration, whitelisted hosts, and removal', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final notifier = WebAppNotifier(prefs);

      const app = WebApp(
        id: 'a1',
        url: 'https://example.com',
        name: 'Example',
      );
      await notifier.addApp(app);
      expect(notifier.state.apps.length, 1);

      final folder = await notifier.addFolder('Work');
      await notifier.moveAppToFolder('a1', folder.id);
      expect(notifier.state.appsInFolder(folder.id).length, 1);

      final cat = await notifier.addCategory('Docs', '📄');
      await notifier.setCategory('a1', cat.id);
      await notifier.renameCategory(cat.id, 'Documentation', '📚');
      expect(
        notifier.state.categories.firstWhere((c) => c.id == cat.id).name,
        'Documentation',
      );
      expect(notifier.findById('a1')?.category, cat.id);

      await notifier.addAppWhitelistedHost('a1', 'CDN.Example.COM');
      expect(notifier.findById('a1')?.whitelistedHosts, ['cdn.example.com']);
      await notifier.removeAppWhitelistedHost('a1', 'cdn.example.com');
      expect(notifier.findById('a1')?.whitelistedHosts, isEmpty);

      await notifier.removeFolder(folder.id);
      expect(notifier.findById('a1')?.folderId, isEmpty);

      await notifier.removeApp('a1');
      expect(notifier.state.apps, isEmpty);
    });
  });
}
