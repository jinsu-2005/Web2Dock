/// URLs for uBlock Origin / EasyList / AdGuard-compatible filter lists.
///
/// Filter lists are fetched on demand at runtime (never bundled in the APK).
/// Each list supports fallback CDN mirrors for high reliability.
class FilterListUrls {
  FilterListUrls._();

  static const List<FilterList> defaults = [
    FilterList(
      id: 'easylist',
      name: 'EasyList',
      url: 'https://ublockorigin.pages.dev/thirdparties/easylist.txt',
      fallbackUrls: [
        'https://easylist.to/easylist/easylist.txt',
      ],
      description: 'Primary ad-blocking filter list',
      license: 'CC BY-SA 3.0',
      enabled: true,
      isTrackerList: false,
    ),
    FilterList(
      id: 'easyprivacy',
      name: 'EasyPrivacy',
      url: 'https://ublockorigin.pages.dev/thirdparties/easyprivacy.txt',
      fallbackUrls: [
        'https://easylist.to/easylist/easyprivacy.txt',
      ],
      description: 'Cross-site tracker and analytics protection',
      license: 'CC BY-SA 3.0',
      enabled: true,
      isTrackerList: true,
    ),
    FilterList(
      id: 'ublock_base',
      name: 'uBlock Base Filters',
      url: 'https://cdn.jsdelivr.net/gh/uBlockOrigin/uAssetsCDN@main/filters/filters.min.txt',
      fallbackUrls: [
        'https://ublockorigin.github.io/uAssetsCDN/filters/filters.min.txt',
        'https://ublockorigin.pages.dev/filters/filters.min.txt',
      ],
      description: 'Curated ad & popup filters by uBlock Origin',
      license: 'GPL v3',
      enabled: true,
      isTrackerList: false,
    ),
    FilterList(
      id: 'ublock_privacy',
      name: 'uBlock Privacy',
      url: 'https://cdn.jsdelivr.net/gh/uBlockOrigin/uAssetsCDN@main/filters/privacy.min.txt',
      fallbackUrls: [
        'https://ublockorigin.github.io/uAssetsCDN/filters/privacy.min.txt',
        'https://ublockorigin.pages.dev/filters/privacy.min.txt',
      ],
      description: 'Additional privacy & telemetry filters',
      license: 'GPL v3',
      enabled: true,
      isTrackerList: true,
    ),
    FilterList(
      id: 'ublock_badware',
      name: 'uBlock Badware Risks',
      url: 'https://ublockorigin.github.io/uAssetsCDN/filters/badware.min.txt',
      fallbackUrls: [
        'https://cdn.jsdelivr.net/gh/uBlockOrigin/uAssetsCDN@main/filters/badware.min.txt',
      ],
      description: 'Blocks known malicious & scam domains',
      license: 'GPL v3',
      enabled: true,
      isTrackerList: false,
    ),
    FilterList(
      id: 'ublock_quickfixes',
      name: 'uBlock Quick Fixes',
      url: 'https://cdn.jsdelivr.net/gh/uBlockOrigin/uAssetsCDN@main/filters/quick-fixes.min.txt',
      fallbackUrls: [
        'https://ublockorigin.github.io/uAssetsCDN/filters/quick-fixes.min.txt',
      ],
      description: 'Rapid hotfixes for anti-adblock & broken sites',
      license: 'GPL v3',
      enabled: true,
      isTrackerList: false,
    ),
    FilterList(
      id: 'ublock_unbreak',
      name: 'uBlock Unbreak',
      url: 'https://cdn.jsdelivr.net/gh/uBlockOrigin/uAssetsCDN@main/filters/unbreak.min.txt',
      fallbackUrls: [
        'https://ublockorigin.github.io/uAssetsCDN/filters/unbreak.min.txt',
      ],
      description: 'Exception rules preventing false-positive site breakage',
      license: 'GPL v3',
      enabled: true,
      isTrackerList: false,
    ),
    FilterList(
      id: 'adguard_mobile',
      name: 'AdGuard Mobile Ads',
      url: 'https://raw.githubusercontent.com/AdguardTeam/FiltersRegistry/master/filters/filter_11_Mobile/filter.txt',
      description: 'Mobile-specific ad networks and banners',
      license: 'GPL v3',
      enabled: true,
      isTrackerList: false,
    ),
    FilterList(
      id: 'urlhaus',
      name: 'URLhaus Malware',
      url: 'https://malware-filter.gitlab.io/urlhaus-filter/urlhaus-filter-ag-online.txt',
      description: 'Active malware distribution URLs',
      license: 'CC0',
      enabled: true,
      isTrackerList: false,
    ),
    FilterList(
      id: 'peterlow',
      name: "Peter Lowe's Ad & Tracking List",
      url: 'https://pgl.yoyo.org/adservers/serverlist.php?hostformat=adblockplus&showintro=0&mimetype=plaintext',
      description: 'Compact ad and tracker server list',
      license: 'Public Domain',
      enabled: true,
      isTrackerList: true,
    ),
  ];
}

class FilterList {
  final String id;
  final String name;
  final String url;
  final List<String> fallbackUrls;
  final String description;
  final String license;
  final bool enabled;
  final bool isTrackerList;
  final bool isCustom;

  const FilterList({
    required this.id,
    required this.name,
    required this.url,
    this.fallbackUrls = const [],
    required this.description,
    required this.license,
    required this.enabled,
    this.isTrackerList = false,
    this.isCustom = false,
  });

  List<String> get allUrls => [url, ...fallbackUrls];

  FilterList copyWith({bool? enabled}) => FilterList(
        id: id,
        name: name,
        url: url,
        fallbackUrls: fallbackUrls,
        description: description,
        license: license,
        enabled: enabled ?? this.enabled,
        isTrackerList: isTrackerList,
        isCustom: isCustom,
      );
}
