/// URLs for uBlock Origin / EasyList / AdGuard-compatible filter lists.
///
/// Filter lists are fetched on demand at runtime (never bundled in the APK).
/// Core 5 high-signal lists are enabled by default; extra specialized lists
/// can be toggled on with one tap in Filter Lists.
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
      description: 'Core ad blocking',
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
      description: 'Trackers & analytics',
      license: 'CC BY-SA 3.0',
      enabled: true,
      isTrackerList: true,
    ),
    FilterList(
      id: 'ublock_base',
      name: 'uBlock Filters',
      url: 'https://cdn.jsdelivr.net/gh/uBlockOrigin/uAssetsCDN@main/filters/filters.min.txt',
      fallbackUrls: [
        'https://ublockorigin.github.io/uAssetsCDN/filters/filters.min.txt',
        'https://ublockorigin.pages.dev/filters/filters.min.txt',
      ],
      description: 'Ads & pop-ups',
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
      description: 'Fixes broken sites',
      license: 'GPL v3',
      enabled: true,
      isTrackerList: false,
    ),
    FilterList(
      id: 'peterlow',
      name: "Peter Lowe's List",
      url: 'https://pgl.yoyo.org/adservers/serverlist.php?hostformat=adblockplus&showintro=0&mimetype=plaintext',
      description: 'Compact ad servers',
      license: 'Public Domain',
      enabled: true,
      isTrackerList: true,
    ),
    FilterList(
      id: 'adguard_mobile',
      name: 'AdGuard Mobile',
      url: 'https://raw.githubusercontent.com/AdguardTeam/FiltersRegistry/master/filters/filter_11_Mobile/filter.txt',
      description: 'Mobile ad networks',
      license: 'GPL v3',
      enabled: false,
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
      description: 'Extra telemetry blocking',
      license: 'GPL v3',
      enabled: false,
      isTrackerList: true,
    ),
    FilterList(
      id: 'ublock_badware',
      name: 'uBlock Badware',
      url: 'https://ublockorigin.github.io/uAssetsCDN/filters/badware.min.txt',
      fallbackUrls: [
        'https://cdn.jsdelivr.net/gh/uBlockOrigin/uAssetsCDN@main/filters/badware.min.txt',
      ],
      description: 'Malware & scam domains',
      license: 'GPL v3',
      enabled: false,
      isTrackerList: false,
    ),
    FilterList(
      id: 'ublock_quickfixes',
      name: 'uBlock Quick Fixes',
      url: 'https://cdn.jsdelivr.net/gh/uBlockOrigin/uAssetsCDN@main/filters/quick-fixes.min.txt',
      fallbackUrls: [
        'https://ublockorigin.github.io/uAssetsCDN/filters/quick-fixes.min.txt',
      ],
      description: 'Anti-adblock hotfixes',
      license: 'GPL v3',
      enabled: false,
      isTrackerList: false,
    ),
    FilterList(
      id: 'urlhaus',
      name: 'URLhaus Malware',
      url: 'https://malware-filter.gitlab.io/urlhaus-filter/urlhaus-filter-ag-online.txt',
      description: 'Active malware URLs',
      license: 'CC0',
      enabled: false,
      isTrackerList: false,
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
