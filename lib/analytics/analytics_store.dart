import 'package:shared_preferences/shared_preferences.dart';

abstract interface class AnalyticsStore {
  Future<bool?> readEnabled();
  Future<void> writeEnabled(bool enabled);
  Future<String?> readIdentifier();
  Future<void> writeIdentifier(String? identifier);
}

class PreferencesAnalyticsStore implements AnalyticsStore {
  PreferencesAnalyticsStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;
  static const _enabledPreferenceKey = 'analytics_consent_v1';

  @override
  Future<bool?> readEnabled() => _preferences.getBool(_enabledPreferenceKey);
  @override
  Future<void> writeEnabled(bool enabled) =>
      _preferences.setBool(_enabledPreferenceKey, enabled);
  @override
  Future<String?> readIdentifier() =>
      _preferences.getString('analytics_installation_id');
  @override
  Future<void> writeIdentifier(String? identifier) => identifier == null
      ? _preferences.remove('analytics_installation_id')
      : _preferences.setString('analytics_installation_id', identifier);
}
