# Changelog

All notable changes to **Web2Dock** are documented here so GitHub Releases stay short and easy to download from mobile.

---

## [2.0.0] - 2026-12-22

Complete rebrand and architectural rebuild from **WebFuseX** to **Web2Dock** under **GNU GPL-3.0**.

### Added
- **Control Handle 2.0:** 7 shapes (`Pill`, `Edge Tab`, `Orb`, `Bar`, `Capsule`, `Squircle`, `Halo Ring`), 4 visual effects (`Glass`, `Glow`, `Solid`, `Minimal`), custom handle colors, live drag-to-dock on any screen edge, Auto-Fade Idle, configurable Long-Press actions (`Back`, `Reload`, `PiP`, `Shield`, `Library`), and smart top/bottom toolbar docking.
- **Custom Expanded Panel Colors:** Style the session control drawer in `Theme`, `OLED Black (#000000)`, `Dark Blue (#0A1628)`, `Royal Navy`, `Carbon`, `Deep Violet`, `Forest`, `Burgundy`, `Site Color`, or any custom RGB/Hex color with automatic contrast adaptation.
- **Web2Dock Shield (Kotlin Engine):** Lock-free `AtomicReference` ABP/uBO filter engine supporting **395,000+ rules** (EasyList, EasyPrivacy, uBlock filters, Peter Lowe, Fanboy Annoyances, and custom lists), cosmetic CSS hiding, cross-site redirect-ad and popunder defense, live Blocked Requests log, and 1-tap host whitelisting.
- **Smart HD Icon Discovery (`FaviconResolver`):** Automatically parses `<link rel="apple-touch-icon">`, `<link rel="icon">`, and Web App Manifest PNGs when standard favicon proxies return 404, caching icons locally for both cards and Android launcher shortcuts.
- **Modular External Catalog Ecosystem:** Ships 100% clean with zero pre-bundled clutter. Connect remote JSON catalogs (auto-converting GitHub/Gist URLs with GitHub Contents API → jsDelivr CDN → raw GitHub failover), import local `.json` files via Android Scoped Storage, or open one-tap `web2dock://catalog?url=...` links.
- **Minimalist Catalog Grid & Dedicated Settings Catalog Section:** Clean icon-first Catalog Grid cards with 1-tap `+` add badges, long-press quick actions, dedicated `Catalog` section in Settings, and step-by-step Catalog help guide.
- **Privacy-First Permissions:** Camera, Microphone, and Location stay **off by default** with zero upfront OS nagging; Android only prompts if enabled and a website actually requests access.
- **Per-App Sandboxing & Security:** AndroidX WebKit `ProfileStore` cookie/storage isolation, True Incognito auto-wipe, native `BiometricPrompt` lock, HTTPS-Only auto-upgrade, hardened `intent://` link sanitization, and Device & Per-Site permission controls.
- **Video-Focused PiP, Updates & Local Backups:** Active HTML5 video Picture-in-Picture, optional background audio, GitHub Releases auto-update check, and complete offline JSON Backup & Restore.
- **Official Website:** Live mobile-first landing page at https://jinsu-2005.github.io/Web2Dock/.

### Fixed
- Resolved Flutter assertion crashes when opening context dialogs (`_dependents.isEmpty`), catalog grid bottom overflows, Indian ISP `raw.githubusercontent.com` feed timeouts, redirect-ad leaks, and double-framed adaptive shortcut icons.

---

## [1.0.4] - Legacy Archive (WebFuseX)
- Initial legacy release published under the former **WebFuseX** name (tag `v1.0.3`). Superseded by **Web2Dock v2.0.0**.
