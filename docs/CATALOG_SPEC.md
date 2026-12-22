# Web2Dock External Catalog Specification (v2)

Web2Dock separates the core open-source app from community and user-maintained catalogs. Anyone can publish a standalone JSON catalog in a separate GitHub repository, GitHub Gist, Cloudflare Pages site, or share a local `.json` file — and users can integrate it into Web2Dock in seconds.

## How Users Integrate a Catalog

1. **One-Tap Deep Link** — Share a link formatted as:
   ```text
   web2dock://catalog?url=https%3A%2F%2Fraw.githubusercontent.com%2FUSER%2FREPO%2Fmain%2Fcatalog.json
   ```
   Tapping this link on Android opens Web2Dock directly with a preview confirmation dialog (name, author, app count) before adding the feed.
2. **Remote URL Subscription** — Open **Home → Catalog → Sources → Add URL** (or **Settings → Catalog Feeds**).
   - Standard GitHub file links (`https://github.com/USER/REPO/blob/main/catalog.json`) and GitHub Gist links (`https://gist.github.com/USER/GIST_ID`) are automatically converted to raw JSON endpoints.
   - Feeds are cached offline locally and can be refreshed anytime.
3. **Local `.json` File Import / Paste JSON** — Open **Sources → Import File** to pick any `.json` file from device storage (zero storage permissions required), or **Paste JSON** directly.

---

## JSON Schema (v2)

See [`docs/catalog_template.json`](catalog_template.json) for a copy-paste starter file.

```json
{
  "schemaVersion": 2,
  "name": "My Catalog Name",
  "description": "Optional summary displayed in Catalog Sources",
  "author": "MaintainerHandle",
  "homepage": "https://github.com/user/my-catalog",
  "updatedAt": "2026-12-22",
  "categories": [
    {
      "id": "unique_category_id",
      "title": "Display Title",
      "emoji": "🎬",
      "sortOrder": 0
    }
  ],
  "apps": [
    {
      "id": "unique_app_id",
      "primaryUrl": "https://example.com/",
      "mirrors": [
        "https://mirror1.example.org/",
        "https://mirror2.example.net/"
      ],
      "name": "Display Name",
      "description": "Optional one-line note (e.g. schedule features)",
      "scheduleUrl": "https://example.com/schedule",
      "faviconOverride": "https://example.com/icon.png",
      "categoryId": "unique_category_id",
      "badges": ["Tag1", "Tag2"],
      "priority": 10,
      "isFeatured": true
    }
  ]
}
```

### Field Reference

| Field | Required | Notes |
| --- | --- | --- |
| `schemaVersion` | No | `1` or `2` (defaults to `1`). |
| `name` | Recommended | Shown in **Catalog Sources** and confirmation dialogs. |
| `description` | No | Shown in **Catalog Sources**. |
| `author` | No | Displayed as attribution under the catalog name. |
| `categories[].id` | Yes | Stable slug referenced by `apps[].categoryId`. |
| `categories[].title` | Yes | Display heading and Home filter chip label. |
| `apps[].id` | Yes | Unique stable ID across the catalog. |
| `apps[].primaryUrl` | Yes | Must be `http://` or `https://`. |
| `apps[].mirrors` | No | Ordered failover URLs tested automatically during health checks. |
| `apps[].description` | No | Compact 1-line subtitle displayed on catalog cards. |
| `apps[].scheduleUrl` | No | Adds a quick **Open Schedule** action to the catalog card. |
| `apps[].faviconOverride` | No | Optional custom icon URL (auto-fetched at 128px if omitted). |
| `apps[].badges` | No | Up to 3 short pills displayed on the catalog card. |
| `apps[].priority` | No | Higher integer sorts first within its category. |

### Validation & Safety Rules
- Maximum payload size: **2 MB**.
- Only `http://` and `https://` URLs are accepted (`javascript:`, `file:`, `intent:`, etc. are rejected).
- Duplicate app IDs within a feed are automatically skipped.
- Missing category definitions referenced by `categoryId` are auto-generated cleanly.
