# Changelog

All notable changes to **Web2Dock** (formerly WebFuseX) are documented in this file.

## [2.0.0] - 2026-12-22

Complete architectural rebuild, security hardening, and open-source rebrand to **Web2Dock** under **GNU GPL-3.0**.

### Rebranding & Repository Hygiene
- Rebranded application to **Web2Dock** (`io.github.jinsu2005.web2dock`, `web2dock://app/<id>`).
- Added official GNU GPL-3.0 `LICENSE` file.
- Removed 166 third-party vendored files (`NativeAlphaForAndroid-1.5.2/`), a 52.6 MB tracked debug APK, stale IDE files, and 34 unused packages/codegen dependencies.
- Enabled R8 code shrinking, resource shrinking, and scoped ProGuard rules for release builds.
- Added automatic data migration from legacy `WebFuseX` / `StreamNest` `SharedPreferences` keys.

### Web2Dock Shield v2 (Ad & Tracker Blocking)
- Replaced lock-heavy filter matching with a lock-free `AtomicReference<CompiledRuleSet>` engine in Kotlin.
- Added full ABP/uBO modifier support: `$third-party`, `$~third-party`, `$domain=`, resource types (`$script`, `$image`, `$subdocument`, etc.), `$important`, `$badfilter`, wildcards (`*`), and separators (`^`).
- Added sanitized per-domain cosmetic CSS element hiding.
- Added real-time **Blocked Requests Log** and 1-tap global/per-app host whitelisting.
- Fixed broken filter list URLs with primary CDN mirrors, fallbacks, conditional `ETag` caching, and `trackerBlockingEnabled` filtering.

### WebView Engine, Security & Compatibility
- Fixed `ProfileManager` true per-app cookie/storage isolation and eliminated main-thread `clearAllData` crashes.
- Fixed WebView instance destruction when toggling live settings (now updated dynamically via `updateSettings`).
- Fixed OAuth/SSO popup leaks with managed in-app modal WebView dialogs.
- Added full HTML5 file upload (`onShowFileChooser`), authenticated & `blob:` downloads, custom error/SSL pages, and JS dialog support (`alert`/`confirm`/`prompt`).
- Hardened `intent://` URI handling against Intent Redirection (stripped component/selector/URI grants, blocked self-package targeting, added `browser_fallback_url` support).
- Derived clean mobile/desktop Chrome User-Agents dynamically from installed WebView version.
- Added **HTTPS-Only Mode** with automatic HTTP fallback and per-app exception support.
- Added runtime Android permission handling (`CAMERA`, `RECORD_AUDIO`, `LOCATION`) and removed unused `WAKE_LOCK` permission.
- Improved Picture-in-Picture (`PiP`) and background audio lifecycle handling.

### Catalog, UI/UX & New Features
- Migrated hardcoded catalog to maintainable JSON (`assets/catalog/default_catalog.json`), pruned dead/broken/403/404/451 sites, updated redirected domains, and added on-demand throttled health checking + mirror failover.
- Added **Custom Catalog JSON Feed** subscriptions.
- Added **Biometric App Lock** (`androidx.biometric:biometric`) for locking individual WebApps.
- Added **Find in Page** and global/per-app **Text Zoom (`70%–160%`)**.
- Added **JSON Backup & Restore** for apps, folders, categories, settings, and site permissions.
- Redesigned all screens in adaptive **Material 3 Light & Dark themes** with unified installed + catalog search, fixed ID-based category filtering & manager, consistent `AppIconAvatar` support for custom gallery icons, and fixed catalog preview & shortcut pinning.

### Testing & CI
- Added Kotlin JUnit tests for `ShieldRuleEngine` and `UrlPolicy`.
- Added Dart unit and widget tests for backup serialization, settings/permissions migration, library state management, catalog integrity, and core screens.
- Added GitHub Actions CI workflow running `flutter analyze`, `flutter test`, Kotlin unit tests, and Android build verification.

---

## [1.0.4] - 2026-06-29
- Legacy WebFuseX release with initial Flutter + Android WebView prototype, basic filter lists, and hardcoded catalog.
