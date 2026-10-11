import 'package:flutter/services.dart';
import '../core/app_logger.dart';

/// Platform bridge for WebKit Multi-Profile storage isolation & data clearing.
class StorageChannel {
  StorageChannel._();

  static const MethodChannel _channel = MethodChannel('io.github.jinsu2005.web2dock/storage');

  static Future<bool> clearCache() async {
    try {
      return await _channel.invokeMethod<bool>('clearCache') ?? false;
    } catch (e) {
      AppLogger.error('StorageChannel', 'clearCache failed', e);
      return false;
    }
  }

  static Future<bool> clearCookies() async {
    try {
      return await _channel.invokeMethod<bool>('clearCookies') ?? false;
    } catch (e) {
      AppLogger.error('StorageChannel', 'clearCookies failed', e);
      return false;
    }
  }

  static Future<bool> clearWebStorage() async {
    try {
      return await _channel.invokeMethod<bool>('clearWebStorage') ?? false;
    } catch (e) {
      AppLogger.error('StorageChannel', 'clearWebStorage failed', e);
      return false;
    }
  }

  static Future<bool> clearAllData() async {
    try {
      return await _channel.invokeMethod<bool>('clearAllData') ?? false;
    } catch (e) {
      AppLogger.error('StorageChannel', 'clearAllData failed', e);
      return false;
    }
  }

  static Future<bool> clearProfileData(String profileId) async {
    try {
      return await _channel.invokeMethod<bool>('clearProfileData', {'profileId': profileId}) ??
          false;
    } catch (e) {
      AppLogger.error('StorageChannel', 'clearProfileData failed', e);
      return false;
    }
  }

  static Future<bool> deleteProfile(String profileId) async {
    try {
      return await _channel.invokeMethod<bool>('deleteProfile', {'profileId': profileId}) ?? false;
    } catch (e) {
      AppLogger.error('StorageChannel', 'deleteProfile failed', e);
      return false;
    }
  }
}
