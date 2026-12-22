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
            'networkRules': 42500,
            'exceptionRules': 45,
            'cosmeticRules': 3200,
            'loadedFiles': 5,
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
    expect(find.text('Search apps & catalog…'), findsOneWidget);
    expect(find.byTooltip('Manage categories'), findsOneWidget);
    expect(find.text('Catalog'), findsOneWidget);
    expect(find.text('Check'), findsOneWidget);
  });

  testWidgets('AdvancedSettingsScreen renders concise bold settings and Shield stats',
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
    expect(find.text('Ad Blocker'), findsOneWidget);
    expect(find.text('42.5k rules active'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Auto-Detect Updates'),
      350,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Auto-Detect Updates'), findsOneWidget);
    expect(find.text('Check for Updates'), findsOneWidget);
  });
}
