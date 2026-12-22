# Contributing to Web2Dock

Thank you for helping improve **Web2Dock**! Contributions of all kinds — bug reports, feature suggestions, code pull requests, filter/compatibility fixes, and external catalog templates — are welcome.

---

## Ways to Contribute

1. **Report a Bug:** Open a [Bug Report](https://github.com/jinsu-2005/Web2Dock/issues/new?template=bug_report.yml) with your Android version, device model, and reproduction steps.
2. **Suggest a Feature:** Open a [Feature Request](https://github.com/jinsu-2005/Web2Dock/issues/new?template=feature_request.yml) explaining the real user problem it solves.
3. **Contribute to the External Catalog:** Website catalog entries live separately at **[jinsu-2005/web2dock-catalog](https://github.com/jinsu-2005/web2dock-catalog)** so the core app stays lightweight and modular.
4. **Submit a Pull Request:** Fork the repo, make focused changes on a feature branch, run all checks below, and open a PR against `main`.

---

## Local Development Setup

### Prerequisites
- **Flutter SDK** `3.38+` (Dart `3.10+`)
- **JDK 17+**
- **Android SDK** (`compileSdk 36`, `minSdk 26`)

### Run Checks Before Opening a PR
Every PR must pass the exact checks executed by GitHub Actions CI:

```bash
flutter pub get
flutter analyze --fatal-infos
flutter test
cd android && ./gradlew testDebugUnitTest && cd ..
flutter build apk --debug
```

---

## Coding Guidelines
- **Privacy first:** Never introduce telemetry, analytics SDKs, or upfront permission prompts.
- **No phantom toggles:** Every setting in `AppSettings` must be wired to live runtime behavior.
- **Concise UI copy:** Keep Settings and dialogs short, bold, and readable on small Android screens.
- **Keep Kotlin engine lock-free:** `ShieldRuleEngine` runs on WebView IO threads — preserve atomic immutable snapshots.

---

## License

By contributing to Web2Dock, you agree that your contributions will be licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE).
