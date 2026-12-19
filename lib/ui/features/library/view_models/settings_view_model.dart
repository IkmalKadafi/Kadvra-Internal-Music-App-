import 'package:flutter/foundation.dart';
import 'package:kadvra/data/repositories/settings_repository.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({required SettingsRepository settingsRepository})
    : _settingsRepository = settingsRepository;

  final SettingsRepository _settingsRepository;

  List<String> _pipedInstances = List<String>.of(
    SettingsRepository.defaultPipedInstances,
  );
  List<String> get pipedInstances => List.unmodifiable(_pipedInstances);

  String _userAgent = SettingsRepository.defaultUserAgent;
  String get userAgent => _userAgent;

  int _cacheQuotaBytes = SettingsRepository.quota1Gb;
  int get cacheQuotaBytes => _cacheQuotaBytes;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  Future<void> load() async {
    _isLoading = true;
    notifyListeners();
    try {
      _pipedInstances = await _settingsRepository.getPipedInstances();
      _userAgent = await _settingsRepository.getUserAgent();
      _cacheQuotaBytes = await _settingsRepository.getCacheQuotaBytes();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateCacheQuota(int bytes) async {
    await _settingsRepository.setCacheQuotaBytes(bytes);
    _cacheQuotaBytes = bytes;
    notifyListeners();
  }

  Future<void> updatePipedInstances(List<String> instances) async {
    await _settingsRepository.setPipedInstances(instances);
    _pipedInstances = await _settingsRepository.getPipedInstances();
    notifyListeners();
  }

  Future<void> updateUserAgent(String userAgent) async {
    await _settingsRepository.setUserAgent(userAgent);
    _userAgent = await _settingsRepository.getUserAgent();
    notifyListeners();
  }
}
