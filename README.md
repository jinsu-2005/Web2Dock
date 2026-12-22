<div align="center">

<img src="AppIcon.png" alt="Web2Dock Logo" width="104" height="104" />

# Web2Dock

**Turn any website into a fast, isolated, ad-free Android app.**

[![Official Website](https://img.shields.io/badge/Website-jinsu--2005.github.io%2FWeb2Dock-6366F1?style=for-the-badge&logo=googlechrome&logoColor=white)](https://jinsu-2005.github.io/Web2Dock/)
[![Catalog Directory](https://img.shields.io/badge/Catalog_Directory-Browse_Apps-A855F7?style=for-the-badge&logo=compass&logoColor=white)](https://jinsu-2005.github.io/web2dock-catalog/#top)
[![Latest Release](https://img.shields.io/github/v/release/jinsu-2005/Web2Dock?style=for-the-badge&color=22C55E)](https://github.com/jinsu-2005/Web2Dock/releases/latest)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-3B82F6?style=for-the-badge)](LICENSE)

[Official Website](https://jinsu-2005.github.io/Web2Dock/) · [Direct APK Download (Universal)](https://github.com/jinsu-2005/Web2Dock/releases/latest/download/Web2Dock-universal.apk) · [Web2Dock Catalog Directory](https://jinsu-2005.github.io/web2dock-catalog/#top) · [Changelog](CHANGELOG.md)

</div>

---

> **Looking for ready-to-add web apps?**  
> Visit **[Web2Dock Catalog — Community Web App Directory](https://jinsu-2005.github.io/web2dock-catalog/#top)** to browse community catalogs and connect feeds to Web2Dock in one tap.

---

## Screenshots

<div align="center">
  <table>
    <tr>
      <td align="center"><img src="docs/screenshots/01-home-light.webp" width="185" alt="Home Hub Light Mode" /><br /><sub><b>Home Hub (Light)</b></sub></td>
      <td align="center"><img src="docs/screenshots/02-my-apps-dark.webp" width="185" alt="My Apps Dark Mode" /><br /><sub><b>My Apps (Dark)</b></sub></td>
      <td align="center"><img src="docs/screenshots/03-catalog-grid-dark.webp" width="185" alt="Minimal Catalog Grid" /><br /><sub><b>Minimal Catalog Grid</b></sub></td>
      <td align="center"><img src="docs/screenshots/04-app-menu-dark.webp" width="185" alt="Pin and Per-App Quick Actions" /><br /><sub><b>Pin &amp; Quick Actions</b></sub></td>
    </tr>
    <tr>
      <td align="center"><img src="docs/screenshots/05-settings-shield-dark.webp" width="185" alt="Web2Dock Shield Dark Mode" /><br /><sub><b>Shield (395k+ Rules)</b></sub></td>
      <td align="center"><img src="docs/screenshots/06-settings-shield-light.webp" width="185" alt="Web2Dock Shield Light Mode" /><br /><sub><b>Light Theme Settings</b></sub></td>
      <td align="center"><img src="docs/screenshots/09-handle-studio.webp" width="185" alt="Control Handle Studio" /><br /><sub><b>Control Handle Studio</b></sub></td>
      <td align="center"><img src="docs/screenshots/10-session-toolbar-oled.webp" width="185" alt="OLED Black Session Toolbar" /><br /><sub><b>Session Toolbar</b></sub></td>
    </tr>
  </table>
</div>

---

## Key Features

- **Add Websites to Home Screen:** Pin any website directly to your Android launcher with a custom name, adaptive HD icon, and one-tap launch into an isolated app session.
- **Web2Dock Shield:** Lock-free Kotlin ad blocker running **395,000+ ABP/uBO rules** with cosmetic hiding, redirect & popunder blocking, live Blocked Log, and 1-tap whitelisting.
- **True Per-App Isolation & Biometric Lock:** Separate AndroidX WebKit cookies and storage per WebApp, auto-wiping Incognito mode, and native fingerprint/PIN lock.
- **Control Handle 2.0:** 7 shapes (`Pill`, `Edge Tab`, `Orb`, `Bar`, `Capsule`, `Squircle`, `Halo Ring`), 4 effects (`Glass`, `Glow`, `Solid`, `Minimal`), live drag-to-dock on any edge, and custom **OLED Black**, **Dark Blue**, **Site**, or **RGB/Hex** expanded panel colors.
- **Privacy-First Permissions:** Camera, Microphone, and Location stay **off by default**. Android never nags on startup and only asks if you enable a toggle and a website requests access.
- **Smart HD Icon Discovery:** Automatically fetches crisp `apple-touch-icon` and Web App Manifest PNGs when standard favicon proxies fail, and caches them for cards and Home Screen shortcuts.
- **Modular External Catalogs:** Ships empty with zero bloat. Connect the **[Web2Dock Catalog Directory](https://jinsu-2005.github.io/web2dock-catalog/#top)**, paste any GitHub/Gist JSON URL (with automatic jsDelivr CDN fallback), import a local `.json` file, or tap a `web2dock://catalog?url=...` deep link.
- **Native Media, Folders & Backups:** Video-focused Picture-in-Picture, optional background audio, dynamic Mobile/Desktop User-Agents, folders, GitHub Releases update checker, and full offline JSON Backup & Restore.

---

## Direct Download

1-click APK downloads for Android 8.0+ (API 26+) — or browse [all releases](https://github.com/jinsu-2005/Web2Dock/releases) and the [full changelog](CHANGELOG.md):

| Direct Download | Size | Best For |
| --- | --- | --- |
| **[Web2Dock-universal.apk](https://github.com/jinsu-2005/Web2Dock/releases/latest/download/Web2Dock-universal.apk)** | ~54 MB | **Recommended** — works on every Android 8.0+ phone, tablet & Chromebook (`arm64`, `armv7`, `x86_64`) |
| **[Web2Dock-arm64-v8a.apk](https://github.com/jinsu-2005/Web2Dock/releases/latest/download/Web2Dock-arm64-v8a.apk)** | ~19 MB | Smaller download for modern 64-bit Android phones |
| **[Web2Dock-armeabi-v7a.apk](https://github.com/jinsu-2005/Web2Dock/releases/latest/download/Web2Dock-armeabi-v7a.apk)** | ~17 MB | Smaller download for older 32-bit Android phones |
| **[SHA256SUMS.txt](https://github.com/jinsu-2005/Web2Dock/releases/latest/download/SHA256SUMS.txt)** | 1 KB | Verify APK integrity |

---

## Build from Source

Requires **Flutter 3.38+**, **JDK 17+**, and **Android SDK (API 36)**.

```bash
flutter pub get
flutter analyze --fatal-infos
flutter test
cd android && ./gradlew :app:testDebugUnitTest && cd ..
flutter build apk --release --split-per-abi
flutter build apk --release
```

---

## Contributing & Security

- **Contributions:** PRs, bug reports, and feature ideas are welcome — read [CONTRIBUTING.md](CONTRIBUTING.md) and our [Code of Conduct](CODE_OF_CONDUCT.md).
- **Catalog Entries:** Community site listings live in [jinsu-2005/web2dock-catalog](https://github.com/jinsu-2005/web2dock-catalog) (see [Catalog v2 Spec](docs/CATALOG_SPEC.md)).
- **Security:** Report vulnerabilities privately following [SECURITY.md](SECURITY.md).
- **Changelog:** Full release history is kept in [CHANGELOG.md](CHANGELOG.md) so GitHub Releases stay compact.

---

## License

Copyright (C) 2025–2026 [Jinsu J](https://github.com/jinsu-2005).

Web2Dock is free, open-source software licensed under the **GNU General Public License v3.0 (GPL-3.0)** or any later version. See [LICENSE](LICENSE) for full terms.
