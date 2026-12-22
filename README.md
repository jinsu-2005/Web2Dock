# Web2Dock

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![Platform: Android](https://img.shields.io/badge/Platform-Android%208.0%2B-3DDC84.svg)](android/)
[![Flutter](https://img.shields.io/badge/Flutter-3.38%2B-02569B.svg)](pubspec.yaml)

**Turn any website into an isolated, ad-free native Android app experience.**

Web2Dock *(formerly WebFuseX)* is a lightweight, privacy-focused, open-source Android application licensed under **GNU GPL-3.0**. Each website you add runs in its own isolated WebKit profile with per-app cookies and storage, pinned launcher shortcuts, built-in ABP/uBO content blocking (**Web2Dock Shield**), Picture-in-Picture support, and zero bundled telemetry.

---

## Key Features

### Isolated WebApp Sandbox
- **Per-App Profile Isolation**: Uses AndroidX WebKit `ProfileStore` (where supported by WebView) so cookies, logins, caches, and site storage stay isolated per WebApp.
- **True Incognito Mode**: Automatically wipes isolated profile cookies and storage when an Incognito session closes.
- **Home Screen Launcher Shortcuts**: Pins adaptive shortcuts using custom gallery icons, site favicons, or crisp letter badges, and cleans them up when apps are uninstalled.
- **Biometric App Lock**: Lock sensitive WebApps behind Android's native `BiometricPrompt` (fingerprint, face unlock, or device PIN).

### Web2Dock Shield (Ad & Tracker Blocking)
- **Lock-Free Native Filter Engine**: Rewritten in Kotlin using `AtomicReference` snapshots for zero-lock request interception on WebView's IO threads.
- **Modern ABP / uBlock Origin Syntax**: Supports `$third-party` / `$~third-party`, `$domain=`, resource types (`$script`, `$image`, `$subdocument`, `$xmlhttprequest`, etc.), `$important`, `$badfilter`, hosts-file entries, wildcards (`*`), and separator tokens (`^`).
- **Cosmetic Element Hiding**: Injects sanitized per-domain CSS hiding rules after DOM load to remove empty ad containers.
- **Blocked Requests Inspector & 1-Tap Whitelist**: View blocked requests in real time during any session and whitelist broken hosts globally or per app.
- **Reliable Filter List Sync**: Supports EasyList, EasyPrivacy, uBlock filters, Peter Lowe, Fanboy Annoyances, plus custom filter list URLs with conditional `ETag` caching and CDN fallback mirrors.

### Browsing & Compatibility
- **Modern WebView Compatibility**: Dynamic Chrome mobile/desktop User-Agents (automatically derived from the installed Chromium WebView version with `; wv` stripped), desktop viewport scaling, OAuth/SSO popup dialogs, HTML5 `<input type="file">` uploads, authenticated & `blob:` downloads, and custom error/SSL warning screens.
- **HTTPS-Only Mode**: Automatically upgrades public `http://` navigations to `https://` with automatic HTTP fallback and per-app overrides.
- **Hardened Intent Routing**: Strips component/selector/URI-grant extras from `intent://` links, blocks self-package spoofing, and honors `browser_fallback_url`.
- **Session Controls**: Collapsible floating notch toolbar, Find in Page, per-app & global Text Zoom (`70%–160%`), Picture-in-Picture (`PiP`), optional background audio playback, two-finger swipe reload, and auto-refresh.

### Modular Catalog, Organization & Backup
- **Bring Your Own Websites & External Catalogs**: Ships completely clean with zero pre-bundled bloat — add any website directly with `+ Add`, or connect external JSON catalogs via remote URL (auto-converting GitHub & Gist links), local `.json` file import, or one-tap `web2dock://catalog?url=...` links, complete with on-demand health checks and automatic mirror failover. See [docs/CATALOG_SPEC.md](docs/CATALOG_SPEC.md) to build and host your own catalog.
- **Folders & Custom Categories**: Organize installed apps with folders, favorites, recently used strips, unified search across installed apps and catalog, and ID-safe custom categories.
- **JSON Backup & Restore**: Export and restore all installed WebApps, folders, categories, global settings, and per-site permissions with zero cloud dependency.
- **Material 3 Light & Dark Themes**: Follows system theme or lets you pick Light or Dark mode, plus optional algorithmic webpage darkening.

---

## Architecture

```
lib/
├── core/                      # Theme (M3 Light/Dark), logger, color utils, shared AppIconAvatar
├── platform/                  # Typed MethodChannel bridges (engine, shield, shortcut, storage, system)
└── features/
    ├── backup/                # Schema-validated JSON export/import service
    ├── settings/              # Global AppSettings, permissions, filter list manager UI
    ├── shield/                # Filter list manifest, CDN mirrors, ETag sync manager
    ├── splash/                # Branded per-app launch overlay
    ├── web_engine/            # WebSessionScreen, Hybrid Composition WebEngineView, Blocked Log
    ├── website_app/           # Immutable WebApp model, Riverpod library store, AppSettingsSheet
    ├── website_library/       # Home hub, modular cards/menus, JSON CatalogRepository & health prober
    └── website_onboarding/    # AddWebsiteScreen & EditWebsiteScreen flows

android/app/src/main/kotlin/io/github/jinsu2005/web2dock/
├── MainActivity.kt            # FlutterFragmentActivity, ActivityResultLaunchers, PiP, channels
├── engine/
│   ├── ShieldRuleEngine.kt    # Lock-free ABP/uBO network + cosmetic rule engine
│   ├── ProfileManager.kt      # Per-app WebKit ProfileStore isolation & cleanup
│   ├── Web2DockEngineView.kt  # Hardened Android WebView wrapper (OAuth, uploads, downloads, Find)
│   └── Web2DockEngineFactory.kt
├── security/
│   ├── UrlPolicy.kt           # Scheme/origin validation, eTLD+1 same-site check, HTTPS upgrade, UA builder
│   └── BiometricHelper.kt     # Native AndroidX BiometricPrompt wrapper
└── shortcut/
    └── ShortcutHandler.kt     # Pinned shortcut creation (custom icon / favicon / badge) & disable
```

---

## Building from Source

### Prerequisites
- **Flutter SDK** `3.38+` (Dart `3.10+`)
- **JDK 17** or newer
- **Android SDK** (API 36 compileSdk / minSdk 26)

### Setup & Run
```bash
flutter pub get
flutter analyze
flutter test
```

### Run Native Kotlin Unit Tests
```bash
cd android
./gradlew testDebugUnitTest
```

### Release APK Build (R8 Shrunk & Optimized)
```bash
flutter build apk --release --split-per-abi
```

To sign release builds with your own keystore, create `android/key.properties` (gitignored):
```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=YOUR_KEY_ALIAS
storeFile=/absolute/path/to/keystore.jks
```

---

## Known Android WebView Limitations
- **Third-Party Passkeys / WebAuthn**: Managed by the system Android WebView & Credential Manager version on the device.
- **Multi-Profile Isolation**: Requires a modern Android System WebView supporting `WebViewFeature.MULTI_PROFILE` (Android 9+ with up-to-date WebView); older devices gracefully fall back to the default profile.
- **Anti-Bot / Strict Cloudflare Turnstile Challenges**: Sites enforcing aggressive browser-engine fingerprinting or strict WebView exclusion may still require opening via **Open in External Browser** from the session menu.

---

## License

Copyright (C) 2025–2026 Jinsu J.

This program is free software: you can redistribute it and/or modify it under the terms of the **GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version**.

See [LICENSE](LICENSE) for the full text.
