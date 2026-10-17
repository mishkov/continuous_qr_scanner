import 'package:shared_preferences/shared_preferences.dart';

import 'scan_signal.dart';

abstract interface class ScanSettingsStore {
  Future<ScanSignal> readScanSignal();
  Future<void> writeScanSignal(ScanSignal signal);
}

class PreferencesScanSettingsStore implements ScanSettingsStore {
  PreferencesScanSettingsStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;
  static const _scanSignalPreferenceKey = 'scan_signal';

  @override
  Future<ScanSignal> readScanSignal() async => ScanSignal.fromStoredValue(
    await _preferences.getString(_scanSignalPreferenceKey),
  );

  @override
  Future<void> writeScanSignal(ScanSignal signal) =>
      _preferences.setString(_scanSignalPreferenceKey, signal.name);
}
