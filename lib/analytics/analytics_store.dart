import 'package:shared_preferences/shared_preferences.dart';

abstract interface class AnalyticsStore {
  Future<bool?> readEnabled();
  Future<void> writeEnabled(bool enabled);
  Future<String?> readIdentifier();
  Future<void> writeIdentifier(String? identifier);
  Future<String?> readScanSignal();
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

  // TODO: you implicitly read setting value that is managed in separate place. Don't do that. Instead pass some SettingsStorage or SettingsController (or any better name) to place where the value is needed.
  @override
  Future<String?> readScanSignal() => _preferences.getString('scan_signal');
}
