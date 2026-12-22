# Security Policy

## Supported Versions

Only the latest stable release of **Web2Dock** receives security fixes:

| Version | Supported |
| --- | --- |
| `2.0.x` (Web2Dock) | Yes |
| `1.x` (Legacy WebFuseX) | No |

## Security Architecture Highlights

- **Per-App Isolation:** Uses AndroidX WebKit `ProfileStore` where supported by the device's system WebView.
- **Intent Hardening:** `UrlPolicy.kt` strips component/selector/URI-grant extras from `intent://` links and blocks self-package spoofing.
- **Privacy Defaults:** Camera, Microphone, and Location stay off by default and are never requested on launch.
- **Zero Telemetry:** No analytics, ad SDKs, or external crash reporting.

## Reporting a Vulnerability

If you discover a security vulnerability (for example: intent redirection, WebView sandbox bypass, JavaScript bridge injection, or unsafe deep-link handling):

1. **Do not** open a public issue with exploit details.
2. Use GitHub's **Private Vulnerability Reporting** under the **Security** tab of `jinsu-2005/Web2Dock` (or contact [@jinsu-2005](https://github.com/jinsu-2005)).
3. Include steps to reproduce, affected Android/WebView version, and potential impact.

We aim to acknowledge reports within 72 hours and coordinate a fix before public disclosure.
