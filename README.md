<div align="center">

<img src="AppIcon.png" alt="Web2Dock Logo" width="104" height="104" />

# Web2Dock

**Turn any website into a fast, isolated, ad-free Android app.**

[![Official Website](https://img.shields.io/badge/Website-jinsu--2005.github.io%2FWeb2Dock-6366F1?style=for-the-badge&logo=googlechrome&logoColor=white)](https://jinsu-2005.github.io/Web2Dock/)
[![Catalog Directory](https://img.shields.io/badge/Catalog_Directory-Browse_Apps-A855F7?style=for-the-badge&logo=compass&logoColor=white)](https://jinsu-2005.github.io/web2dock-catalog/#top)
[![Latest Release](https://img.shields.io/github/v/release/jinsu-2005/Web2Dock?style=for-the-badge&color=22C55E)](https://github.com/jinsu-2005/Web2Dock/releases/latest)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-3B82F6?style=for-the-badge)](LICENSE)

[Official Website](https://jinsu-2005.github.io/Web2Dock/) · [Download APK](https://github.com/jinsu-2005/Web2Dock/releases/latest) · [Web2Dock Catalog Directory](https://jinsu-2005.github.io/web2dock-catalog/#top) · [Catalog v2 Spec](docs/CATALOG_SPEC.md)

</div>

---

> **Looking for ready-to-add web apps?**  
> Visit **[Web2Dock Catalog — Community Web App Directory](https://jinsu-2005.github.io/web2dock-catalog/#top)** to browse community catalogs and connect feeds to Web2Dock in one tap.

---

## Screenshots

<div align="center">
  <table>
    <tr>
      <td align="center"><img src="docs/screenshots/home-light.webp" width="185" alt="Home Hub Light Mode" /><br /><sub><b>Home Hub (Light)</b></sub></td>
      <td align="center"><img src="docs/screenshots/drawer-bottom-oled.webp" width="185" alt="OLED Black Bottom Panel" /><br /><sub><b>OLED Black Bottom Panel</b></sub></td>
      <td align="center"><img src="docs/screenshots/drawer-top-blue.webp" width="185" alt="Dark Blue Top Panel" /><br /><sub><b>Dark Blue Top Panel</b></sub></td>
      <td align="center"><img src="docs/screenshots/handle-studio.webp" width="185" alt="Control Handle Studio" /><br /><sub><b>Control Handle Studio</b></sub></td>
    </tr>
    <tr>
      <td align="center"><img src="docs/screenshots/app-menu-dark.webp" width="185" alt="Per-App Menu" /><br /><sub><b>Per-App Quick Actions</b></sub></td>
      <td align="center"><img src="docs/screenshots/settings-shield-dark.webp" width="185" alt="Web2Dock Shield Dark Mode" /><br /><sub><b>Shield (395k+ Rules)</b></sub></td>
      <td align="center"><img src="docs/screenshots/settings-shield-light.webp" width="185" alt="Web2Dock Shield Light Mode" /><br /><sub><b>Light Theme Settings</b></sub></td>
      <td align="center"><img src="docs/screenshots/settings-browsing-dark.webp" width="185" alt="Browsing & Control Handle" /><br /><sub><b>Browsing &amp; DNS</b></sub></td>
    </tr>
  </table>
</div>

---

## Key Features

- **Control Handle 2.0:** 7 shapes (`Pill`, `Edge Tab`, `Orb`, `Bar`, `Capsule`, `Squircle`, `Halo Ring`), 4 effects (`Glass`, `Glow`, `Solid`, `Minimal`), live drag-to-dock on any edge, and custom **OLED Black**, **Dark Blue**, **Site**, or **RGB/Hex** expanded panel colors.
- **Web2Dock Shield:** Lock-free Kotlin ad blocker running **395,000+ ABP/uBO rules** with cosmetic hiding, redirect & popunder blocking, real-time Blocked Log, and 1-tap whitelisting.
- **True Per-App Isolation:** Separate AndroidX WebKit cookies & storage per WebApp, auto-wiping Incognito mode, and native Biometric Lock.
- **Privacy-First Permissions:** Camera, Microphone, and Location stay **off by default**. Android never nags on startup and only asks if you enable a toggle and a website requests access.
- **Smart HD Icon Discovery:** Automatically fetches crisp `apple-touch-icon` and Web App Manifest PNGs when standard favicon proxies fail, and caches them for cards and pinned Home Screen shortcuts.
- **Modular External Catalogs:** Ships empty with zero bloat. Connect the **[Web2Dock Catalog Directory](https://jinsu-2005.github.io/web2dock-catalog/#top)**, paste any GitHub/Gist JSON URL (with automatic jsDelivr CDN fallback), import a local `.json` file, or tap a `web2dock://catalog?url=...` deep link.
- **Native Media & Backups:** Video-focused Picture-in-Picture, optional background audio, dynamic Mobile/Desktop User-Agents, GitHub Releases update checker, and full offline JSON Backup & Restore.

---

## Download

Get the latest Android APK from **[GitHub Releases](https://github.com/jinsu-2005/Web2Dock/releases/latest)**:

| APK | Best For |
| --- | --- |
| `Web2Dock-v2.0.0-arm64-v8a.apk` | Modern 64-bit Android phones (recommended, smallest) |
| `Web2Dock-v2.0.0-armeabi-v7a.apk` | Older 32-bit ARM Android phones |
| `Web2Dock-v2.0.0-universal.apk` | Any Android 8.0+ (API 26+) device |

---

## Build from Source

Requires **Flutter 3.38+**, **JDK 17+**, and **Android SDK (API 36)**.

```bash
flutter pub get
flutter analyze --fatal-infos
flutter test
cd android && ./gradlew testDebugUnitTest && cd ..
flutter build apk --release --split-per-abi
```

---

## License

Open-source under **GNU GPL-3.0**. Built by [Jinsu J](https://github.com/jinsu-2005). See [LICENSE](LICENSE).
