import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../../../core/app_logger.dart';
import '../../../platform/shield_channel.dart';
import '../../settings/domain/app_settings.dart';
import 'filter_list_urls.dart';

/// Downloads, caches (with ETag & 24h TTL), and syncs enabled built-in + custom
/// filter lists into Web2Dock's native ShieldRuleEngine.
class FilterListManager {
  FilterListManager._();

  static const Duration _updateInterval = Duration(hours: 24);
  static Future<ShieldStats>? _inFlightSync;

  /// Resolves the effective list of built-in + custom filter lists according to [settings].
  static List<FilterList> resolveEffectiveLists(AppSettings settings) {
    final resolved = <FilterList>[];

    for (final list in FilterListUrls.defaults) {
      var isEnabled = list.enabled;
      if (settings.disabledFilterLists.contains(list.id)) {
        isEnabled = false;
      } else if (settings.enabledFilterLists.contains(list.id)) {
        isEnabled = true;
      }
      if (list.isTrackerList && !settings.trackerBlockingEnabled) {
        isEnabled = false;
      }
      resolved.add(list.copyWith(enabled: isEnabled));
    }

    for (var i = 0; i < settings.customFilterLists.length; i++) {
      final raw = settings.customFilterLists[i];
      final url = (raw['url'] as String? ?? '').trim();
      if (url.isEmpty) continue;
      final id = (raw['id'] as String?)?.trim().isNotEmpty == true
          ? raw['id'] as String
          : 'custom_${url.hashCode.abs()}';
      resolved.add(
        FilterList(
          id: id,
          name: (raw['name'] as String?)?.trim().isNotEmpty == true
              ? raw['name'] as String
              : url,
          url: url,
          description: url,
          license: 'Custom',
          enabled: raw['enabled'] == true,
          isCustom: true,
        ),
      );
    }

    return resolved;
  }

  /// Deduplicated sync: loads cached lists once immediately, then downloads any
  /// missing/stale lists and ONLY reloads the native engine if files actually changed.
  static Future<ShieldStats> syncWithEngine(
    AppSettings settings, {
    bool forceDownload = false,
  }) async {
    if (!forceDownload && _inFlightSync != null) {
      return _inFlightSync!;
    }
    final future = _performSync(settings, forceDownload: forceDownload);
    _inFlightSync = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightSync, future)) {
        _inFlightSync = null;
      }
    }
  }

  static Future<ShieldStats> _performSync(
    AppSettings settings, {
    required bool forceDownload,
  }) async {
    if (!settings.adBlockerEnabled) {
      await ShieldChannel.clearRules();
      return const ShieldStats();
    }

    final effective = resolveEffectiveLists(settings);
    final enabledLists = effective.where((l) => l.enabled).toList();
    if (enabledLists.isEmpty) {
      await ShieldChannel.clearRules();
      return const ShieldStats();
    }

    // 1. Load existing cached lists immediately for instant startup protection
    ShieldStats? initialStats;
    var loadedFromCacheCount = 0;
    if (!forceDownload) {
      final cached = await getCachedListPaths(enabledLists);
      if (cached.isNotEmpty) {
        initialStats = await ShieldChannel.loadFilterLists(cached);
        loadedFromCacheCount = cached.length;
      }
    }

    // 2. Download any missing or stale lists
    final update = await _updateLists(enabledLists, force: forceDownload);
    if (update.paths.isEmpty) {
      return initialStats ?? await ShieldChannel.getStats();
    }

    // 3. Avoid redundant double-parse if every list was already fresh & loaded from cache!
    if (!forceDownload &&
        !update.anyDownloaded &&
        loadedFromCacheCount == update.paths.length &&
        initialStats != null) {
      return initialStats;
    }

    return ShieldChannel.loadFilterLists(update.paths);
  }

  static Future<Directory> _getCacheDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/shield');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<File> _listFile(String id) async {
    final dir = await _getCacheDir();
    final safeId = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${dir.path}/$safeId.txt');
  }

  static Future<File> _metaFile(String id) async {
    final dir = await _getCacheDir();
    final safeId = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${dir.path}/$safeId.meta');
  }

  static Future<({DateTime? updatedAt, String? etag})> _readMeta(String id) async {
    final metaFile = await _metaFile(id);
    if (!await metaFile.exists()) return (updatedAt: null, etag: null);
    try {
      final lines = await metaFile.readAsLines();
      final ts = lines.isNotEmpty ? DateTime.tryParse(lines[0].trim()) : null;
      final etag = lines.length > 1 && lines[1].trim().isNotEmpty ? lines[1].trim() : null;
      return (updatedAt: ts, etag: etag);
    } catch (_) {
      return (updatedAt: null, etag: null);
    }
  }

  static Future<void> _writeMeta(String id, DateTime ts, String? etag) async {
    final metaFile = await _metaFile(id);
    await metaFile.writeAsString('${ts.toIso8601String()}\n${etag ?? ''}');
  }

  static Future<({String? path, bool changed})> _downloadList(
    FilterList list, {
    bool force = false,
  }) async {
    final file = await _listFile(list.id);
    final meta = await _readMeta(list.id);

    if (!force &&
        await file.exists() &&
        meta.updatedAt != null &&
        DateTime.now().difference(meta.updatedAt!) < _updateInterval) {
      return (path: file.path, changed: false);
    }

    for (final candidateUrl in list.allUrls) {
      try {
        final uri = Uri.tryParse(candidateUrl);
        if (uri == null || !uri.hasScheme) continue;

        final headers = <String, String>{
          'User-Agent': 'Web2Dock/2.0 FilterListFetcher',
          if (!force && meta.etag != null && await file.exists())
            'If-None-Match': meta.etag!,
        };

        final response = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));

        if (response.statusCode == 304 && await file.exists()) {
          await _writeMeta(list.id, DateTime.now(), meta.etag);
          return (path: file.path, changed: false);
        }

        if (response.statusCode == 200 && response.body.isNotEmpty) {
          final tmp = File('${file.path}.tmp');
          await tmp.writeAsString(response.body);
          await tmp.rename(file.path);
          await _writeMeta(list.id, DateTime.now(), response.headers['etag']);
          return (path: file.path, changed: true);
        }
      } catch (e) {
        AppLogger.warn('FilterListManager', 'Failed $candidateUrl for ${list.id}', e);
      }
    }

    if (await file.exists()) return (path: file.path, changed: false);
    return (path: null, changed: false);
  }

  static Future<({List<String> paths, bool anyDownloaded})> _updateLists(
    List<FilterList> lists, {
    bool force = false,
  }) async {
    final enabled = lists.where((l) => l.enabled).toList();
    final paths = <String>[];
    var anyDownloaded = false;

    for (var i = 0; i < enabled.length; i += 3) {
      final chunk = enabled.sublist(i, (i + 3).clamp(0, enabled.length));
      final chunkResults = await Future.wait(
        chunk.map((l) => _downloadList(l, force: force)),
      );
      for (final res in chunkResults) {
        if (res.path != null) paths.add(res.path!);
        if (res.changed) anyDownloaded = true;
      }
    }
    return (paths: paths, anyDownloaded: anyDownloaded);
  }

  static Future<List<String>> getCachedListPaths(List<FilterList> lists) async {
    final results = <String>[];
    for (final list in lists.where((l) => l.enabled)) {
      final file = await _listFile(list.id);
      if (await file.exists()) results.add(file.path);
    }
    return results;
  }

  static Future<void> clearCache() async {
    try {
      final dir = await _getCacheDir();
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (e) {
      AppLogger.warn('FilterListManager', 'clearCache failed', e);
    }
  }
}
