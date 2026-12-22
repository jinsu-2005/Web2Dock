<div align="center">

<img src="AppIcon.png" alt="Web2Dock Logo" width="112" height="112" />

# Web2Dock

**Turn any website into an isolated, ad-free native Android app experience.**

[![Website](https://img.shields.io/badge/Website-jinsu--2005.github.io%2FWeb2Dock-6366F1?style=for-the-badge&logo=googlechrome&logoColor=white)](https://jinsu-2005.github.io/Web2Dock/)
[![Latest Release](https://img.shields.io/github/v/release/jinsu-2005/Web2Dock?style=for-the-badge&color=22C55E)](https://github.com/jinsu-2005/Web2Dock/releases/latest)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-3B82F6?style=for-the-badge)](LICENSE)
[![Android 8.0+](https://img.shields.io/badge/Android-8.0%2B%20(API%2026)-3DDC84?style=for-the-badge&logo=android&logoColor=white)](android/)
[![Flutter + Kotlin](https://img.shields.io/badge/Flutter%203.38%2B%20%2B%20Kotlin-02569B?style=for-the-badge&logo=flutter&logoColor=white)](pubspec.yaml)

[Official Website](https://jinsu-2005.github.io/Web2Dock/) · [Download APK](https://github.com/jinsu-2005/Web2Dock/releases/latest) · [Catalog Repository](https://github.com/jinsu-2005/web2dock-catalog) · [Catalog v2 Spec](docs/CATALOG_SPEC.md) · [Report Bug](https://github.com/jinsu-2005/Web2Dock/issues)

</div>

---

**Web2Dock** *(rebuilt and rebranded from WebFuseX)* is a fast, privacy-first, open-source Android WebApp platform licensed under **GNU GPL-3.0**. Unlike bloated wrapper browsers, Web2Dock gives every website its own isolated AndroidX WebKit profile, guards every request with a lock-free native Kotlin ABP/uBO filter engine (**Web2Dock Shield**), lets you style and place a floating **Control Handle 2.0** anywhere on screen, and connects cleanly to modular external JSON catalogs with zero pre-bundled clutter.

---

## Screenshots

<div align="center">
  <table>
    <tr>
      <td align="center"><img src="docs/screenshots/control-drawer.png" width="210" alt="Dark Blue Control Drawer" /><br /><sub><b>Custom Dark Blue Control Panel</b></sub></td>
      <td align="center"><img src="docs/screenshots/handle-studio.png" width="210" alt="Control Handle Studio" /><br /><sub><b>Control Handle 2.0 Studio</b></sub></td>
      <td align="center"><img src="docs/screenshots/handle-panel-preview.png" width="210" alt="Live Panel Color Preview" /><br /><sub><b>OLED Black &amp; Custom Panel Colors</b></sub></td>
      <td align="center"><img src="docs/screenshots/settings-shield.png" width="210" alt="Web2Dock Shield Settings" /><br /><sub><b>Web2Dock Shield (395k+ Rules)</b></sub></td>
    </tr>
  </table>
</div>

---

## Why Web2Dock Stands Out

### 1. Control Handle 2.0 (Floating & Edge-Docked Session Studio)
Ditch bulky browser bars forever. Web2Dock introduces a fully customizable floating session trigger with a **live interactive preview studio** right inside Settings (or one tap from the palette button inside any open WebApp):
- **7 Custom Shapes:** `Pill`, `Edge Tab` (hugs left/right/top/bottom bezels like an edge grip), `Orb`, `Bar`, `Capsule` (with live Shield blocked counter), `Squircle`, and `Halo Ring`.
- **4 Visual Effects:** Frosted `Glass` (`BackdropFilter` blur + specular rim), `Glow` (neon halo), `Solid`, and `Minimal`.
- **Custom Handle & Expanded Panel Colors:** Style the floating handle with `Theme`, `Site` color, `Accent` gradient, `Mono`, or any custom hex — and style the expanded control panel in **OLED Black (`#000000`)**, **Dark Blue (`#0A1628`)**, **Royal Navy**, **Carbon**, **Deep Violet**, **Forest**, **Burgundy**, **Site Color**, or **any custom RGB/Hex color** with automatic contrast adaptation.
- **Drag Anywhere & Smart Docking:** Drag live across any screen edge with haptic magnetic snapping (or free placement), auto-orientation on Left/Right edges, `10%–100%` opacity, **Auto-Fade Idle**, configurable **Long-Press Quick Actions** (`Back`, `Reload`, `PiP`, `Shield`, `Library`), and automatic bottom/top drawer docking.

### 2. Web2Dock Shield (Lock-Free Native Ad, Tracker & Redirect Blocker)
- **Zero-Lock Kotlin Engine:** Written natively in Kotlin using immutable `AtomicReference` snapshots so WebView IO threads intercept requests with zero lock contention.
- **395,000+ Real Filter Rules:** Full support for EasyList, EasyPrivacy, uBlock Origin filters, Peter Lowe, Fanboy Annoyances, and custom filter list URLs with conditional `ETag` caching and CDN fallback mirrors.
- **Modern ABP / uBO Syntax:** Supports `$third-party`, `$~third-party`, `$domain=`, resource types (`$script`, `$image`, `$subdocument`, `$xmlhttprequest`, `$document`, `$popup`), `$important`, `$badfilter`, hosts entries, `*` wildcards, and `^` separators.
- **Aggressive Redirect-Ad & Popunder Defense:** Evaluates both `DOCUMENT` and `POPUP` rules on cross-site redirects, blocks unsolicited non-gesture redirects, and inspects popup URLs before rendering — while preserving legitimate OAuth/SSO login flows.
- **Cosmetic Hiding & Live Inspector:** Injects sanitized per-domain CSS element hiding rules, exposes a real-time **Blocked Requests Log**, lets you whitelist hosts in 1 tap (globally or per app), and includes a **Private DNS** setup check.

### 3. Per-App Sandboxing, Privacy & Security
- **Per-App WebKit Profile Isolation:** Powered by AndroidX WebKit `ProfileStore` so cookies, sessions, caches, and site storage stay completely isolated per WebApp.
- **True Incognito Mode:** Automatically wipes isolated cookies and storage the moment an Incognito session closes.
- **Native Biometric App Lock:** Lock individual WebApps behind Android's `BiometricPrompt` (fingerprint, face unlock, or device PIN).
- **HTTPS-Only & Hardened Intents:** Auto-upgrades public `http://` navigations with one-tap HTTP fallback, strips unsafe component/selector/URI-grant extras from `intent://` links, and blocks self-package spoofing.
- **Device & Per-Site Permissions Manager:** Inspect OS permission grants and fine-tune Camera, Microphone, Location, and Protected Media per origin.
- **Zero Telemetry:** No analytics SDKs, no crash uploaders, no accounts, and zero background tracking.

### 4. Smart HD Icon Discovery & Adaptive Launcher Shortcuts
- **Automatic SPA / Manifest Icon Resolver:** Built-in `FaviconResolver` automatically parses `<link rel="apple-touch-icon">`, `<link rel="icon">`, and `manifest.webmanifest` raster PNGs whenever Google/DuckDuckGo favicon proxies return 404 or sites serve HTML at `/favicon.ico`, caching icons locally across cards and shortcuts.
- **Adaptive Home Screen Shortcuts:** Pin any WebApp directly to your Android launcher with custom gallery icons, auto-discovered HD favicons, and luminance-sampled backdrops (no double-framed borders), with clean uninstall handling.

### 5. Modular External Catalog Architecture & Companion Catalog Repo
Web2Dock deliberately ships **100% clean and zero-bloat** — you bring your own websites or plug in any community/personal JSON catalog in seconds:
- **Companion Catalog Repo:** Check out **[`jinsu-2005/web2dock-catalog`](https://github.com/jinsu-2005/web2dock-catalog)** for the standalone catalog repository layout and automated JSON schema validation.
- **3 Ways to Integrate Any Catalog:**
  1. **Remote URL Subscription:** Paste any GitHub repo link, `blob/` URL, Gist URL, or direct JSON URL — Web2Dock auto-normalizes GitHub links and fetches resiliently via **GitHub Contents API (`v3.raw`) → jsDelivr CDN → `raw.githubusercontent.com`** so feeds work reliably even on networks that throttle raw GitHub domains.
  2. **One-Tap Deep Links:** Share `web2dock://catalog?url=<encoded-url>` links that open a preview confirmation dialog directly inside Web2Dock.
  3. **Local `.json` Import / Paste JSON:** Import local files via Android Scoped Storage with **zero storage permissions**.
- **Minimalist Grid & Detailed List Views:** Switch between ultra-clean launcher-style Grid cards (icon + title + health dot + 1-tap `+` add + long-press sheet) and rich List cards (descriptions, badges, and schedule quick links).
- **On-Demand Health Checks & Mirror Failover:** Lightweight streaming header probes verify catalog links and automatically fail over to working mirrors.
- Want to host your own catalog? Read **[`docs/CATALOG_SPEC.md`](docs/CATALOG_SPEC.md)** or grab **[`docs/catalog_template.json`](docs/catalog_template.json)**.

### 6. Native Media, Browsing & Offline Backups
- **Video-Focused Picture-in-Picture (PiP):** Enters Android PiP cleanly for active HTML5 video playback, plus optional background audio playback.
- **Modern WebView Compatibility:** Dynamic Chromium-derived Mobile/Desktop User-Agents (with `; wv` stripped), OAuth/SSO popups, HTML5 `<input type="file">` uploads, authenticated & `blob:` downloads, Find in Page, Text Zoom (`70%–160%`), Two-Finger Reload, Auto-Refresh, and algorithmic Dark Websites mode.
- **Built-in Update Checker & Offline JSON Backups:** Optional GitHub Releases update detection plus complete local JSON Export & Restore for all apps, folders, categories, handle styles, and permissions.

---

## Download & Install

Grab the latest pre-built Android APK from **[GitHub Releases](https://github.com/jinsu-2005/Web2Dock/releases/latest)**:

| Package | Recommended For |
| --- | --- |
| `Web2Dock-v2.0.0-arm64-v8a.apk` | Most modern Android phones (smallest & fastest) |
| `Web2Dock-v2.0.0-armeabi-v7a.apk` | Older 32-bit ARM Android devices |
| `Web2Dock-v2.0.0-universal.apk` | Works on all Android architectures (ARM64, ARMv7, x86_64) |

Verify integrity anytime against the `SHA256SUMS.txt` attached to each release.

---

## Architecture

```text
lib/
├── core/                      # Material 3 Light/Dark themes, AppLinks, AppToast, AppIconAvatar
├── platform/                  # Typed MethodChannel bridges, MetadataFetcher & smart FaviconResolver
└── features/
    ├── backup/                # Schema-validated local JSON export/restore
    ├── settings/              # AppSettings, HandleCustomizerScreen, Permissions, Filter Lists, About
    ├── shield/                # Filter list manifest, CDN mirrors & ETag sync manager
    ├── splash/                # Fast branded launch overlay
    ├── updates/               # GitHub Releases auto-update service
    ├── web_engine/            # WebSessionScreen, FloatingControlHandle, Hybrid WebView, Blocked Log
    ├── website_app/           # Immutable WebApp model, Riverpod library store, per-app overrides
    ├── website_library/       # Home hub, CatalogSourcesScreen, CatalogRepository & health prober
    └── website_onboarding/    # AddWebsiteScreen & EditWebsiteScreen flows

android/app/src/main/kotlin/io/github/jinsu2005/web2dock/
├── MainActivity.kt            # FlutterFragmentActivity, Scoped Storage picker, PiP, channels
├── engine/
│   ├── ShieldRuleEngine.kt    # Lock-free ABP/uBO network + cosmetic + popup rule engine
│   ├── ProfileManager.kt      # Per-app WebKit ProfileStore isolation & cleanup
│   ├── Web2DockEngineView.kt  # Hardened Android WebView wrapper (redirects, OAuth, PiP, downloads)
│   └── Web2DockEngineFactory.kt
├── security/
│   ├── UrlPolicy.kt           # Scheme/origin validation, eTLD+1 checks, HTTPS upgrade, UA builder
│   └── BiometricHelper.kt     # Native AndroidX BiometricPrompt wrapper
└── shortcut/
    └── ShortcutHandler.kt     # Adaptive pinned shortcuts with smart icon backdrop sampling
```

---

## Building from Source

### Prerequisites
- **Flutter SDK** `3.38+` (Dart `3.10+`)
- **JDK 17+**
- **Android SDK** (`compileSdk 36` / `minSdk 26`)

### Analyze & Run All Tests
```bash
flutter pub get
flutter analyze --fatal-infos
flutter test
cd android && ./gradlew testDebugUnitTest
```

### Build Optimized Release APKs (R8 Shrunk)
```bash
# Split per ABI (smallest APKs)
flutter build apk --release --split-per-abi

# Universal APK
flutter build apk --release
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
- **Third-Party Passkeys / WebAuthn:** Managed by the device's system Android WebView & Credential Manager.
- **Multi-Profile Isolation:** Requires an up-to-date Android System WebView supporting `WebViewFeature.MULTI_PROFILE` (Android 9+); older setups fall back cleanly to the default profile.
- **Strict Anti-Bot Challenges:** Sites enforcing browser-engine fingerprinting or strict WebView exclusion can always be opened in one tap via **Browser** in the session drawer.

---

## License

Copyright (C) 2025–2026 [Jinsu J](https://github.com/jinsu-2005).

This program is free software: you can redistribute it and/or modify it under the terms of the **GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version**.

See [LICENSE](LICENSE) for the full text.
