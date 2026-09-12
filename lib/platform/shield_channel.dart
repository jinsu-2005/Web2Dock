import 'package:flutter/services.dart';
import '../core/app_logger.dart';

class ShieldStats {
  final int loadedFiles;
  final int networkRules;
  final int cosmeticRules;

  const ShieldStats({
    this.loadedFiles = 0,
    this.networkRules = 0,
    this.cosmeticRules = 0,
  });
}

/// Flutter-side bridge for Web2Dock's lock-free native ShieldRuleEngine.
class ShieldChannel {
  ShieldChannel._();

  static const MethodChannel _channel = MethodChannel('io.github.jinsu2005.web2dock/shield');

  /// Atomically compiles and swaps all filter lists in one batch (zero unprotected gap).
  static Future<ShieldStats> loadFilterLists(List<String> filePaths) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'loadFilterLists',
        {'filePaths': filePaths},
      );
      return ShieldStats(
        loadedFiles: (raw?['loadedFiles'] as num?)?.toInt() ?? 0,
        networkRules: (raw?['networkRules'] as num?)?.toInt() ?? 0,
        cosmeticRules: (raw?['cosmeticRules'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      AppLogger.error('ShieldChannel', 'loadFilterLists failed', e);
      return const ShieldStats();
    }
  }

  static Future<void> clearRules() async {
    try {
      await _channel.invokeMethod<bool>('clearRules');
    } catch (e) {
      AppLogger.warn('ShieldChannel', 'clearRules failed', e);
    }
  }

  static Future<ShieldStats> getStats() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getStats');
      return ShieldStats(
        networkRules: (raw?['networkRules'] as num?)?.toInt() ?? 0,
        cosmeticRules: (raw?['cosmeticRules'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return const ShieldStats();
    }
  }
}
