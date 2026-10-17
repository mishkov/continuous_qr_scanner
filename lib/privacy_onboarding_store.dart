import 'package:shared_preferences/shared_preferences.dart';

abstract interface class PrivacyOnboardingStore {
  Future<bool> readAccepted();
  Future<void> writeAccepted();
}

class PreferencesPrivacyOnboardingStore implements PrivacyOnboardingStore {
  PreferencesPrivacyOnboardingStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;
  static const _acceptedKey = 'privacy_policy_accepted';

  @override
  Future<bool> readAccepted() async =>
      await _preferences.getBool(_acceptedKey) ?? false;

  @override
  Future<void> writeAccepted() => _preferences.setBool(_acceptedKey, true);
}
