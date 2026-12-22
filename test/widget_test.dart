import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web2dock/core/theme/app_theme.dart';
import 'package:web2dock/features/settings/presentation/advanced_settings_screen.dart';
import 'package:web2dock/features/website_app/presentation/web_app_provider.dart';
import 'package:web2dock/features/website_library/presentation/website_library_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('io.github.jinsu2005.web2dock/system'),
      (call) async {
        if (call.method == 'getPrivateDnsStatus') {
          return {'supported': true, 'active': false, 'server': ''};
        }
        if (call.method == 'isMultiProfileSupported') return true;
        if (call.method == 'isBiometricAvailable') return false;
        return null;
      },
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('io.github.jinsu2005.web2dock/shield'),
      (call) async {
        if (call.method == 'getStats') {
          return {
            'networkRules': 1200,
            'exceptionRules': 45,
            'cosmeticRules': 300,
            'loadedFiles': 2,
          };
        }
        return null;
      },
    );
  });

  testWidgets('WebsiteLibraryScreen renders Web2Dock header, search, and catalog',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          theme: Web2DockTheme.light(),
          darkTheme: Web2DockTheme.dark(),
          home: const WebsiteLibraryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Web2Dock'), findsOneWidget);
    expect(find.text('Add Website'), findsOneWidget);
    expect(find.byTooltip('Manage categories'), findsOneWidget);
    expect(find.text('Verified Catalog'), findsOneWidget);
    expect(find.text('Check Health'), findsOneWidget);

    // Toggle search bar on and verify unified hint
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Search installed apps & catalog…'), findsOneWidget);
  });

  testWidgets('AdvancedSettingsScreen renders Shield diagnostics and Backup options',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          theme: Web2DockTheme.dark(),
          home: const AdvancedSettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Enable Shield Globally'), findsOneWidget);
    expect(find.text('1200 network & 300 cosmetic rules active'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Export Backup (JSON)'),
      350,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Export Backup (JSON)'), findsOneWidget);
  });
}
