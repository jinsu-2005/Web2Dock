import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/app_links.dart';
import '../../../core/app_logger.dart';

class UpdateCheckResult {
  final bool hasUpdate;
  final String currentVersion;
  final String latestVersion;
  final String releaseUrl;
  final String releaseNotes;
  final String? error;

  const UpdateCheckResult({
    required this.hasUpdate,
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseUrl,
    this.releaseNotes = '',
    this.error,
  });
}

/// Checks GitHub Releases for newer versions of Web2Dock with zero telemetry.
class UpdateService {
  UpdateService._();

  static Future<UpdateCheckResult> checkForUpdates({
    String currentVersion = AppLinks.appVersion,
  }) async {
    try {
      final response = await http
          .get(
            Uri.parse(AppLinks.githubLatestReleaseApi),
            headers: {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'Web2Dock/$currentVersion',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 404) {
        return UpdateCheckResult(
          hasUpdate: false,
          currentVersion: currentVersion,
          latestVersion: currentVersion,
          releaseUrl: AppLinks.githubReleases,
        );
      }

      if (response.statusCode != 200) {
        return UpdateCheckResult(
          hasUpdate: false,
          currentVersion: currentVersion,
          latestVersion: currentVersion,
          releaseUrl: AppLinks.githubReleases,
          error: 'HTTP ${response.statusCode}',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final rawTag = (data['tag_name'] as String? ?? '').trim();
      final latest = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
      final htmlUrl =
          (data['html_url'] as String?)?.trim().isNotEmpty == true
              ? data['html_url'] as String
              : AppLinks.githubReleases;
      final notes = (data['body'] as String? ?? '').trim();

      final newer = latest.isNotEmpty && isNewerVersion(latest, currentVersion);
      return UpdateCheckResult(
        hasUpdate: newer,
        currentVersion: currentVersion,
        latestVersion: latest.isNotEmpty ? latest : currentVersion,
        releaseUrl: htmlUrl,
        releaseNotes: notes,
      );
    } catch (e) {
      AppLogger.warn('UpdateService', 'Update check failed', e);
      return UpdateCheckResult(
        hasUpdate: false,
        currentVersion: currentVersion,
        latestVersion: currentVersion,
        releaseUrl: AppLinks.githubReleases,
        error: 'Network error',
      );
    }
  }

  /// Returns true if [candidate] is strictly newer than [current] (semver `major.minor.patch`).
  static bool isNewerVersion(String candidate, String current) {
    final cParts = _parseParts(candidate);
    final curParts = _parseParts(current);
    final maxLen = cParts.length > curParts.length ? cParts.length : curParts.length;
    for (var i = 0; i < maxLen; i++) {
      final a = i < cParts.length ? cParts[i] : 0;
      final b = i < curParts.length ? curParts[i] : 0;
      if (a > b) return true;
      if (a < b) return false;
    }
    return false;
  }

  static List<int> _parseParts(String version) {
    final clean = version.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('-').first;
    return clean.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  }
}
