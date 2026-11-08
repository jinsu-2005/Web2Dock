import 'dart:convert';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/permissions_provider.dart';
import '../../website_app/domain/web_app.dart';
import '../../website_library/domain/web_app_category.dart';
import '../../website_library/domain/web_app_folder.dart';

class BackupPayload {
  final List<WebApp> apps;
  final List<WebAppFolder> folders;
  final List<WebAppCategory> categories;
  final AppSettings settings;
  final AppPermissions permissions;

  const BackupPayload({
    required this.apps,
    required this.folders,
    required this.categories,
    required this.settings,
    required this.permissions,
  });
}

/// Serializes and validates full Web2Dock JSON backups (apps, folders, categories,
/// settings, and site permissions).
class BackupService {
  BackupService._();

  static const int currentSchemaVersion = 2;

  static String encodeBackup(BackupPayload payload) {
    final map = <String, dynamic>{
      'app': 'Web2Dock',
      'schemaVersion': currentSchemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'apps': payload.apps.map((a) => a.toJson()).toList(),
      'folders': payload.folders.map((f) => f.toJson()).toList(),
      'categories': payload.categories.map((c) => c.toJson()).toList(),
      'settings': payload.settings.toJson(),
      'permissions': payload.permissions.toJson(),
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  static BackupPayload decodeBackup(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup file must be a JSON object.');
    }
    if (decoded['apps'] is! List) {
      throw const FormatException('Backup JSON is missing the "apps" list.');
    }

    final apps = (decoded['apps'] as List)
        .whereType<Map<String, dynamic>>()
        .map(WebApp.fromJson)
        .where((a) => a.id.isNotEmpty && a.url.isNotEmpty)
        .toList();

    final folders = (decoded['folders'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .map(WebAppFolder.fromJson)
            .where((f) => f.id.isNotEmpty)
            .toList() ??
        const <WebAppFolder>[];

    final categories = (decoded['categories'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .map(WebAppCategory.fromJson)
            .where((c) => c.id.isNotEmpty)
            .toList() ??
        List<WebAppCategory>.from(WebAppCategory.defaults);

    final settings = decoded['settings'] is Map<String, dynamic>
        ? AppSettings.fromJson(decoded['settings'] as Map<String, dynamic>)
        : const AppSettings();

    final permissions = decoded['permissions'] is Map<String, dynamic>
        ? AppPermissions.fromJson(decoded['permissions'] as Map<String, dynamic>)
        : AppPermissions.initial();

    return BackupPayload(
      apps: apps,
      folders: folders,
      categories: categories,
      settings: settings,
      permissions: permissions,
    );
  }
}
