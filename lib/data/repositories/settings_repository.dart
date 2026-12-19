import 'dart:convert';
import 'package:kadvra/data/database/app_database.dart';

class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  static const String _keyPipedInstances = 'piped_instances';
  static const String _keyUserAgent = 'custom_user_agent';
  static const String _keyCacheQuotaBytes = 'cache_quota_bytes';

  static const int quota500Mb = 500 * 1024 * 1024;
  static const int quota1Gb = 1024 * 1024 * 1024;
  static const int quota2Gb = 2 * 1024 * 1024 * 1024;
  static const int quota5Gb = 5 * 1024 * 1024 * 1024;

  static const List<int> quotaOptions = [
    quota500Mb,
    quota1Gb,
    quota2Gb,
    quota5Gb,
  ];

  static const List<String> defaultPipedInstances = [
    'https://pipedapi.kavin.rocks',
    'https://pipedapi.adminforge.de',
    'https://api.piped.private.coffee',
  ];

  static const String defaultUserAgent =
      'Kadvra/1.0 (Android; Personal Music Player)';

  String _normalizeInstanceUrl(String url) {
    final trimmed = url.trim();
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  Future<List<String>> getPipedInstances() async {
    final raw = await _db.getConfigValue(_keyPipedInstances);
    if (raw == null || raw.isEmpty) {
      return List<String>.of(defaultPipedInstances);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final list = decoded
            .map((e) => _normalizeInstanceUrl(e.toString()))
            .where((e) => e.startsWith('http://') || e.startsWith('https://'))
            .toList();
        if (list.isNotEmpty) return list;
      }
    } catch (_) {
      // Fallback to defaults if config JSON is malformed.
    }
    return List<String>.of(defaultPipedInstances);
  }

  Future<void> setPipedInstances(List<String> instances) async {
    final cleaned = instances
        .map(_normalizeInstanceUrl)
        .where((e) => e.startsWith('http://') || e.startsWith('https://'))
        .toList();
    await _db.setConfigValue(_keyPipedInstances, jsonEncode(cleaned));
  }

  Future<String> getUserAgent() async {
    final raw = await _db.getConfigValue(_keyUserAgent);
    if (raw == null || raw.trim().isEmpty) {
      return defaultUserAgent;
    }
    return raw.trim();
  }

  Future<void> setUserAgent(String userAgent) async {
    final trimmed = userAgent.trim();
    await _db.setConfigValue(
      _keyUserAgent,
      trimmed.isEmpty ? defaultUserAgent : trimmed,
    );
  }

  Future<int> getCacheQuotaBytes() async {
    final raw = await _db.getConfigValue(_keyCacheQuotaBytes);
    final parsed = raw == null ? null : int.tryParse(raw);
    if (parsed == null || parsed <= 0) {
      return quota1Gb;
    }
    return parsed;
  }

  Future<void> setCacheQuotaBytes(int bytes) async {
    if (bytes <= 0) {
      throw ArgumentError.value(bytes, 'bytes', 'Quota must be positive');
    }
    await _db.setConfigValue(_keyCacheQuotaBytes, bytes.toString());
  }
}
