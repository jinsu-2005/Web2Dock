import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/app_logger.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_toast.dart';
import 'features/settings/presentation/app_settings_provider.dart';
import 'features/shield/data/filter_list_manager.dart';
import 'features/updates/data/update_service.dart';
import 'features/web_engine/presentation/web_session_screen.dart';
import 'features/website_app/presentation/web_app_provider.dart';
import 'features/website_library/presentation/catalog_sources_screen.dart';
import 'features/website_library/presentation/website_library_screen.dart';
import 'features/website_onboarding/presentation/add_website_screen.dart';
import 'platform/favicon_resolver.dart';
import 'platform/shortcut_channel.dart';
import 'platform/system_channel.dart';

final initialAppIdProvider = Provider<String?>((ref) => null);
final initialCatalogUrlProvider = Provider<String?>((ref) => null);
final rootNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLogger.error(
      'FlutterError',
      details.exceptionAsString(),
      details.exception,
      details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.error('PlatformError', error.toString(), error, stack);
    return true;
  };

  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    ),
  );

  final results = await Future.wait([
    SharedPreferences.getInstance(),
    ShortcutChannel.getInitialAppId(),
    SystemChannel.getInitialCatalogUrl(),
  ]);
  final prefs = results[0] as SharedPreferences;
  final initialAppId = results[1] as String?;
  final initialCatalogUrl = results[2] as String?;
  FaviconResolver.initialize(prefs);

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        initialAppIdProvider.overrideWithValue(initialAppId),
        initialCatalogUrlProvider.overrideWithValue(initialCatalogUrl),
      ],
      child: const Web2DockApp(),
    ),
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final shortcutAppId = ref.read(initialAppIdProvider);
  final settings = ref.read(appSettingsProvider);
  final apps = ref.read(webAppNotifierProvider).apps;

  String startLocation = '/';
  if (shortcutAppId != null && shortcutAppId.isNotEmpty) {
    startLocation = '/session/$shortcutAppId';
  } else if (settings.restorePreviousSession &&
      settings.lastActiveAppId.isNotEmpty &&
      apps.any((a) => a.id == settings.lastActiveAppId)) {
    startLocation = '/session/${settings.lastActiveAppId}';
  }

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: startLocation,
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: WebsiteLibraryScreen()),
      ),
      GoRoute(
        path: '/add',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: AddWebsiteScreen()),
      ),
      GoRoute(
        path: '/app/:appId',
        redirect: (context, state) {
          final appId = state.pathParameters['appId'] ?? '';
          return appId.isEmpty ? '/' : '/session/$appId';
        },
      ),
      GoRoute(
        path: '/session/:appId',
        pageBuilder: (context, state) {
          final appId = state.pathParameters['appId'] ?? '';
          return NoTransitionPage(child: WebSessionScreen(appId: appId));
        },
      ),
    ],
  );
});

class Web2DockApp extends ConsumerStatefulWidget {
  const Web2DockApp({super.key});

  @override
  ConsumerState<Web2DockApp> createState() => _Web2DockAppState();
}

class _Web2DockAppState extends ConsumerState<Web2DockApp> {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();

    ShortcutChannel.setLaunchListener((appId) {
      if (mounted && appId.isNotEmpty) {
        ref.read(routerProvider).go('/session/$appId');
      }
    });

    SystemChannel.setCatalogDeepLinkListener((url) {
      if (mounted && url.isNotEmpty) {
        _handleCatalogDeepLink(url);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runDeferredStartupTasks();
      final initialCatalogUrl = ref.read(initialCatalogUrlProvider);
      if (initialCatalogUrl != null && initialCatalogUrl.isNotEmpty) {
        _handleCatalogDeepLink(initialCatalogUrl);
      }
    });
  }

  Future<void> _handleCatalogDeepLink(String rawUrl) async {
    final navContext = rootNavigatorKey.currentContext;
    if (navContext == null || !mounted) return;
    await showConfirmExternalCatalogDialog(navContext, ref, rawUrl);
  }

  Future<void> _runDeferredStartupTasks() async {
    // Brief yield so initial frames render at full 60/120fps with zero jank
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    await _syncShieldOnStartup();
    await _autoCheckUpdatesIfDue();
  }

  Future<void> _syncShieldOnStartup() async {
    try {
      final settings = ref.read(appSettingsProvider);
      final stats = await FilterListManager.syncWithEngine(settings);
      if (stats.loadedFiles > 0 && mounted) {
        await ref.read(appSettingsProvider.notifier).markFilterListsUpdated();
      }
    } catch (e) {
      AppLogger.warn('Startup', 'Background filter list sync failed', e);
    }
  }

  Future<void> _autoCheckUpdatesIfDue() async {
    try {
      final settings = ref.read(appSettingsProvider);
      if (!settings.autoCheckUpdates) return;
      final last = settings.lastUpdateCheckAt;
      if (last != null &&
          DateTime.now().difference(last) < const Duration(hours: 24)) {
        return;
      }
      final res = await UpdateService.checkForUpdates();
      if (!mounted) return;
      await ref.read(appSettingsProvider.notifier).markUpdateChecked();
      if (res.hasUpdate && _messengerKey.currentState != null) {
        showAppToastWithMessenger(
          _messengerKey.currentState!,
          'Web2Dock v${res.latestVersion} is available.',
          actionLabel: 'Download',
          onAction: () => SystemChannel.openUrl(res.releaseUrl),
          duration: const Duration(seconds: 4),
        );
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(appSettingsProvider.select((s) => s.themeMode));

    return MaterialApp.router(
      title: 'Web2Dock',
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      theme: Web2DockTheme.light(),
      darkTheme: Web2DockTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
